import Foundation

enum ShelfPresentationState: Equatable {
    case collapsed
    case dragHover
    case expanded
    case draggingOut

    var isExpanded: Bool {
        self != .collapsed
    }
}

