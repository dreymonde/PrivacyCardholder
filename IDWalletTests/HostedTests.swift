//
//  HostedTests.swift
//  IDWalletTests
//

import Testing

/// Suites that put the app's screens up in a window of the host app, or share `tmp/Export`, are
/// nested here so that `.serialized` keeps any two of them from running at once: they share the
/// key window and the export folder.
@Suite("In the app's window", .serialized)
struct HostedTests {}
