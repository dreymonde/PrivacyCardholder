//
//  SwiftUI+Extensions.swift
//  IDWallet
//
//  Created by Oleg on 5/2/26.
//

import SwiftUI

protocol EnvironmentReading: AnyObject { }
extension UIView: EnvironmentReading { }
extension UIViewController: EnvironmentReading { }

extension EnvironmentReading {
    @MainActor func observeEnvironment<Value>(
        _ keyPath: KeyPath<EnvironmentValues, Value>,
        via view: UIView,
        assignTo: ReferenceWritableKeyPath<Self, Value?>
    ) {
        let readerView = EnvironmentReaderView<Value>(keyPath: keyPath) { [weak self] value in
            guard let self else { return }
            self[keyPath: assignTo] = value
        }
        let hosting = UIHostingConfiguration(content: { readerView }).makeContentView()
        view.addSubview(hosting)
    }
}

extension EnvironmentReading where Self: UIView {
    @MainActor func observeEnvironment<Value>(
        _ keyPath: KeyPath<EnvironmentValues, Value>,
        assignTo: ReferenceWritableKeyPath<Self, Value?>
    ) {
        observeEnvironment(keyPath, via: self, assignTo: assignTo)
    }
}

extension EnvironmentReading where Self: UIViewController {
    @MainActor func observeEnvironment<Value>(
        _ keyPath: KeyPath<EnvironmentValues, Value>,
        assignTo: ReferenceWritableKeyPath<Self, Value?>
    ) {
        observeEnvironment(keyPath, via: self.view, assignTo: assignTo)
    }
}


struct EnvironmentReaderView<Value>: View {
    @Environment private var value: Value
    let onResolve: (Value) -> Void
    
    init(
        keyPath: KeyPath<EnvironmentValues, Value>,
        onResolve: @escaping (Value) -> Void
    ) {
        self._value = Environment(keyPath)
        self.onResolve = onResolve
    }
    
    var body: some View {
        HStack {
            let env = value
            let _ = onResolve(env)
            EmptyView()
        }
        .onAppear {
            let _ = value
        }
    }
}
