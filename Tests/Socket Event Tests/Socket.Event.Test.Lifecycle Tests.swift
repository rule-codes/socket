#if Event
    import IO
    import Kernel
    import Testing
    import Thread_Event

    @testable import Socket_Event

    extension Socket.Event.Test {
        @Test
        func `owned shutdown is idempotent rejects new work and still closes descriptors`() async {
            let io: IO<Socket.Capabilities>
            do throws(POSIX.Kernel.Event.Failure) {
                io = try .events()
            } catch {
                Issue.record("Owned events factory unavailable: \(error)")
                return
            }
            let descriptor: POSIX.Kernel.Socket.Descriptor
            do throws(POSIX.Kernel.Socket.Error) {
                descriptor = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            } catch {
                Issue.record("Socket creation failed: \(error)")
                return
            }
            await io.runner.shutdown()
            await io.runner.shutdown()

            do throws(Socket.Error) {
                _ = try await io.accept(on: descriptor)
                Issue.record("Owned IO must reject new work after its lifecycle stops.")
            } catch {
                #expect(error == .ioShutdown)
            }

            await io.close(consume descriptor)
        }

        @Test
        func `owned shutdown stops loop but retains actor and executor until owner deinit`()
            async throws(POSIX.Kernel.Event.Failure)
        {
            var actor: POSIX.Kernel.Event.Actor? = try POSIX.Kernel.Event.Actor()
            weak var weakActor: POSIX.Kernel.Event.Actor?
            weakActor = actor
            var owner: Socket.Event.Owner? = Socket.Event.Owner(actor!)
            actor = nil

            #expect(weakActor != nil)
            await owner!.shutdown()
            await owner!.shutdown()
            _ = owner!.actor
            #expect(
                weakActor != nil,
                "Shutdown must retain the actor backing the runner for the owner lifetime."
            )

            owner = nil

            #expect(
                weakActor == nil,
                "Actor release belongs to owner/IO deinitialization, not shutdown."
            )
        }

        @Test
        func `concurrent owned shutdown callers all join actor shutdown completion`()
            async throws(POSIX.Kernel.Event.Failure)
        {
            let actor = try POSIX.Kernel.Event.Actor()
            let owner = Socket.Event.Owner(actor)

            await withTaskGroup(of: Void.self) { group in
                for _ in 0..<8 {
                    group.addTask {
                        await owner.shutdown()
                    }
                }
            }

            do throws(Socket.Error) {
                _ = try owner.snapshot()
                Issue.record("Every completed shutdown caller must leave new operations rejected.")
            } catch {
                #expect(error == .ioShutdown)
            }
            _ = owner.actor
        }

        @Test
        func `caller owned runner shutdown leaves actor usable and caller controlled`() async {
            let actor: POSIX.Kernel.Event.Actor
            do throws(POSIX.Kernel.Event.Failure) {
                actor = try POSIX.Kernel.Event.Actor()
            } catch {
                Issue.record("Caller-owned actor unavailable: \(error)")
                return
            }
            let io = IO<Socket.Capabilities>.events(on: actor)
            let descriptor: POSIX.Kernel.Socket.Descriptor
            do throws(POSIX.Kernel.Socket.Error) {
                descriptor = try POSIX.Kernel.Socket.Create.create(domain: .inet, kind: .stream)
            } catch {
                Issue.record("Socket creation failed: \(error)")
                return
            }

            await io.runner.shutdown()
            do throws(Socket.Error) {
                _ = try await io.accept(on: descriptor)
                Issue.record("Accepting on a socket that does not listen must fail.")
            } catch {
                #expect(
                    error != .ioShutdown,
                    "Caller-owned runner shutdown must leave the capabilities usable."
                )
            }
            await io.close(consume descriptor)

            await actor.shutdown()
        }
    }
#endif
