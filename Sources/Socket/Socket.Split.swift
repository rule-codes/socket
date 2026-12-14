internal import Ownership

extension Socket {

    internal enum Split {}
}

extension Socket.Split {

    internal static func run<Read: Sendable, Write: Sendable, Failure: Swift.Error>(
        _ handle: inout Socket.Handle,
        capabilities: Socket.Capabilities,
        reading: @Sendable (borrowing Socket.Reader) async throws(Failure) -> Read,
        writing: @Sendable (borrowing Socket.Writer) async throws(Failure) -> Write
    ) async -> (read: Result<Read, Failure>, write: Result<Write, Failure>) {
        let writes = await capabilities.writing?() ?? capabilities
        let box = UnsafeMutablePointer<Socket.Handle>.allocate(capacity: 1)
        unsafe box.initialize(to: consume handle)
        let shared = unsafe Shared(pointer: UnsafePointer(box))
        let (read, write) = await withoutActuallyEscaping(reading) { reading in
            await withoutActuallyEscaping(writing) { writing in
                await withTaskGroup(of: Outcome<Read, Write, Failure>.self) { group in
                    group.addTask {
                        do throws(Failure) {
                            let reader = Socket.Reader(
                                handle: unsafe Ownership.Borrow(shared.pointer),
                                capabilities: capabilities
                            )
                            return .read(.success(try await reading(reader)))
                        } catch {
                            return .read(.failure(error))
                        }
                    }
                    group.addTask {
                        do throws(Failure) {
                            let writer = Socket.Writer(
                                handle: unsafe Ownership.Borrow(shared.pointer),
                                capabilities: writes
                            )
                            return .write(.success(try await writing(writer)))
                        } catch {
                            return .write(.failure(error))
                        }
                    }
                    var read: Result<Read, Failure>?
                    var write: Result<Write, Failure>?
                    while let outcome = await group.next() {
                        switch outcome {
                        case .read(let result):
                            if case .failure = result { group.cancelAll() }
                            read = result

                        case .write(let result):
                            if case .failure = result { group.cancelAll() }
                            write = result
                        }
                    }
                    guard let read, let write else {
                        preconditionFailure("a split ends only after both of its halves ended")
                    }
                    return (read, write)
                }
            }
        }
        handle = unsafe box.move()
        unsafe box.deallocate()
        return (read, write)
    }
}
