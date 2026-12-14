#if Completion && os(Linux)
    import IO
    import Kernel
    import Testing
    import Thread_Completion

    @testable import Socket_Completion

    extension Socket.Completion.Test {
        @Test
        func `owned shutdown is idempotent rejects new work and still closes handles`() async {
            let io: IO<Socket.Capabilities>
            do throws(Socket.Error) {
                io = try await .completion()
            } catch {
                Issue.record("Owned completion factory unavailable: \(error)")
                return
            }
            let handle: Socket.Handle
            do throws(Socket.Error) {
                handle = try await io.open(Self.stream())
            } catch {
                Issue.record("Opening a handle failed: \(error)")
                return
            }
            await io.runner.shutdown()
            await io.runner.shutdown()

            do throws(Socket.Error) {
                let late = try await io.open(Self.stream())
                await io.close(consume late)
                Issue.record("Owned IO must reject new work after its lifecycle stops.")
            } catch {
                #expect(error == .ioShutdown)
            }

            await io.close(consume handle)
        }

        @Test
        func `caller owned runner shutdown leaves actor usable and caller controlled`() async {
            let actor: POSIX.Kernel.Completion.Actor
            do throws(POSIX.Kernel.Completion.Error) {
                actor = try POSIX.Kernel.Completion.Actor()
            } catch {
                Issue.record("Caller-owned actor unavailable: \(error)")
                return
            }
            let io = IO<Socket.Capabilities>.completion(on: actor, group: .none)

            await io.runner.shutdown()
            let handle: Socket.Handle
            do throws(Socket.Error) {
                handle = try await io.open(Self.stream())
            } catch {
                Issue.record("Caller-owned runner shutdown must leave open usable: \(error)")
                await actor.shutdown()
                return
            }
            do throws(Socket.Error) {
                _ = try await io.accept(on: handle)
                Issue.record("Accepting on a socket that does not listen must fail.")
            } catch {
                #expect(
                    error != .ioShutdown,
                    "Caller-owned runner shutdown must leave the capabilities usable."
                )
            }
            await io.close(consume handle)

            await actor.shutdown()
        }
    }

    extension Socket.Completion.Test {

        static func stream() throws(Socket.Error) -> POSIX.Kernel.Descriptor {
            let descriptor: POSIX.Kernel.Descriptor
            do throws(POSIX.Kernel.Socket.Error) {
                descriptor = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            } catch {
                throw Socket.Error(error)
            }
            try Socket.Event.prepare(descriptor)
            return descriptor
        }
    }
#endif
