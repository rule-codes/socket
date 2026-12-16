#if !os(Windows)
    public import Kernel_Event
    import Ownership
    import Stream
    public import Thread_Event

    extension Socket {

        public static func connect(
            toFirstOf addresses: [Address],
            delay: Duration = .milliseconds(250),
            on events: Kernel.Event.Actor,
            clock: some _Concurrency.Clock<Duration> = ContinuousClock()
        ) async throws(Unreachable) -> Connection {
            let order = alternating(addresses)
            let winner = Ownership.Slot<Connection>()
            let failures = await withTaskGroup(of: Step.self) { group in
                var failures: [Int: Failure] = [:]
                var next = 0
                func start() {
                    guard next < order.count else { return }
                    let (index, address) = (next, order[next])
                    next += 1
                    group.addTask {
                        do throws(Failure) {
                            _ = winner.store(try await connect(to: address, on: events))
                            return .connected
                        } catch {
                            return .failed(index, error)
                        }
                    }
                    guard next < order.count else { return }
                    group.addTask {
                        do { try await clock.sleep(until: clock.now.advanced(by: delay), tolerance: nil) } catch {}
                        return .waited(index)
                    }
                }
                start()
                steps: for await step in group {
                    switch step {
                    case .connected: break steps

                    case .failed(let index, let failure):
                        failures[index] = failure
                        if index == next - 1, !Task.isCancelled { start() }

                    case .waited(let index):
                        if index == next - 1, !Task.isCancelled { start() }
                    }
                }
                group.cancelAll()
                return failures
            }
            if let connection = winner.take() { return connection }
            throw Unreachable(attempts: failures.sorted { $0.key < $1.key }.map { .init(address: order[$0.key], failure: $0.value) })
        }

        static func alternating(_ addresses: [Address]) -> [Address] {
            guard let family = addresses.first?.family else { return [] }
            var same = addresses.filter { $0.family == family }[...]
            var others = addresses.filter { $0.family != family }[...]
            var order: [Address] = []
            while !same.isEmpty || !others.isEmpty {
                if let address = same.popFirst() { order.append(address) }
                if let address = others.popFirst() { order.append(address) }
            }
            return order
        }

        private enum Step: Sendable {
            case connected
            case failed(Int, Failure)
            case waited(Int)
        }
    }
#endif
