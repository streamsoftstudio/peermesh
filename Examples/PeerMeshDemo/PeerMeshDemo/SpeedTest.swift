//
//  SpeedTest.swift
//  PeerMeshDemo
//
//  Created by Andrija Milovanovic on 8.12.2026.
//

import Foundation
import PeerMesh

/// Measures how fast data gets to another phone when it's sent the way an app would send a
/// file: as messages of the largest size, each one sent once the one before it is confirmed.
struct SpeedTest {

    /// The amounts a test can send.
    static let sizes = [64 * 1024, 256 * 1024, 1024 * 1024]

    enum Outcome: Equatable {
        case finished
        case failed(String)
    }

    /// Tells the receiving phone which test a message belongs to.
    let number: UInt32
    /// How many messages the test sends.
    let count: Int
    /// The links between the two phones when the test started, if the other phone was in reach.
    let hops: Int?
    /// The messages confirmed so far or, on the receiving phone, the messages that arrived.
    var completed = 0
    /// The time from sending the first message to the latest confirmation.
    var elapsed: Duration = .zero
    /// How the test ended, or `nil` while it runs.
    var outcome: Outcome?

    /// The amount of data the test sends.
    var size: Int {
        count * Mesh.maximumMessageSize
    }
}

// MARK: - Messages

extension SpeedTest {

    /// The first byte of every test message. It never occurs in UTF-8, so a chat message can't
    /// be mistaken for a test message.
    private static let marker: UInt8 = 0xFF

    /// The test's message with the given index: the marker, the test's number, the index and
    /// the number of messages, then zeros up to the largest message size.
    func message(_ index: Int) -> Data {
        let header: [UInt8] = [
            Self.marker,
            UInt8(truncatingIfNeeded: number >> 24),
            UInt8(truncatingIfNeeded: number >> 16),
            UInt8(truncatingIfNeeded: number >> 8),
            UInt8(truncatingIfNeeded: number),
            UInt8(truncatingIfNeeded: index >> 8),
            UInt8(truncatingIfNeeded: index),
            UInt8(truncatingIfNeeded: count >> 8),
            UInt8(truncatingIfNeeded: count),
        ]
        var message = Data(count: Mesh.maximumMessageSize)
        message.replaceSubrange(0..<header.count, with: header)
        return message
    }

    /// What the receiving phone reads from a test message.
    struct Piece {
        let number: UInt32
        let index: Int
        let count: Int

        /// Reads a test message, or returns `nil` for any other message.
        init?(_ message: Data) {
            let header = Array(message.prefix(9))
            guard header.count == 9, header[0] == SpeedTest.marker else { return nil }
            number = header[1...4].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            index = Int(header[5]) << 8 | Int(header[6])
            count = Int(header[7]) << 8 | Int(header[8])
            guard index < count else { return nil }
        }
    }
}

// MARK: - Describing

extension SpeedTest {

    /// An amount of data, such as "256 KB".
    static func describe(size: Int) -> String {
        size >= 1024 * 1024 ? "\(size / (1024 * 1024)) MB" : "\(size / 1024) KB"
    }

    /// How the test is going, as the phone that runs it shows it.
    var progress: String {
        switch outcome {
        case nil where completed == 0:
            "Sending..."
        case nil:
            "\(completed) of \(count) confirmed, \(rate)"
        case .finished:
            "\(rate): \(count) messages in \(seconds) s"
        case .failed(let reason) where completed == 0:
            "Stopped: \(reason)"
        case .failed(let reason):
            "Stopped after \(completed) of \(count) at \(rate): \(reason)"
        }
    }

    /// How much of the test has arrived, as the receiving phone shows it.
    var arrivals: String {
        completed == count ? "All \(count) messages arrived" : "\(completed) of \(count) messages arrived"
    }

    /// The data confirmed so far divided by the time it took, such as "18.4 KB/s".
    private var rate: String {
        let seconds = elapsed / .seconds(1)
        let kilobytesPerSecond = seconds > 0 ? Double(completed * Mesh.maximumMessageSize) / 1024 / seconds : 0
        return "\(kilobytesPerSecond.formatted(.number.precision(.fractionLength(1)))) KB/s"
    }

    private var seconds: String {
        (elapsed / .seconds(1)).formatted(.number.precision(.fractionLength(1)))
    }
}
