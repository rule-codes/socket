public import IO
import Ownership
import Stream

extension Socket {

    public static func connect(
        toFirstOf addresses: [Address],
        delay: Duration = .milliseconds(250),
        io: IO<Capabilities>,
        clock: some _Concurrency.Clock<Duration> = ContinuousClock()
    ) async throws(Unreachable) -> Connection {
        let order = alternating(addresses)
        let winner = Ownership.Slot<Connection>()
        let failures = await withTaskGroup(of: Step.self) { group in
            var failures: [Int: Failure] = [:]
            var rest = order[...]
            func start() {
                guard let address = rest.popFirst() else { return }
                let index = rest.startIndex
                group.addTask {
                    do throws(Failure) {
                        _ = winner.store(try await connect(to: address, io: io))
                        return .connected
                    } catch {
                        return .failed(index, error)
                    }
                }
                guard !rest.isEmpty else { return }
                group.addTask {
                    await wait(delay, on: clock)
                    return .waited(index)
                }
            }
            start()
            steps: for await step in group {
                switch step {
                case .connected: break steps

                case .failed(let index, let failure):
                    failures[index] = failure
                    if failures.count == order.count { break steps }
                    if index == rest.startIndex, !Task.isCancelled { start() }

                case .waited(let index):
                    if index == rest.startIndex, !Task.isCancelled { start() }
                }
            }
            group.cancelAll()
            return failures
        }
        if let connection = winner.take() { return connection }
        throw Unreachable(
            attempts: zip(1..., order).compactMap { index, address in
                failures[index].map { .init(address: address, failure: $0) }
            }
        )
    }

    private static func wait(_ delay: Duration, on clock: some _Concurrency.Clock<Duration>) async {
        var rest = delay
        while rest > .zero {
            let part = min(rest, .seconds(86_400))
            do { try await clock.sleep(for: part) } catch { return }
            rest -= part
        }
    }

    static func alternating(_ addresses: [Address]) -> [Address] {
        guard let family = addresses.first?.family else { return [] }
        var same = ArraySlice(addresses.filter { $0.family == family })
        var others = ArraySlice(addresses.filter { $0.family != family })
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
