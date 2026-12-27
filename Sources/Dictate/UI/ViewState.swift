import SwiftUI

/// SwiftUI's `@State`, written this way because recent SDKs also have a macro of that name, which
/// only full Xcode can expand.
typealias ViewState = SwiftUI.State
