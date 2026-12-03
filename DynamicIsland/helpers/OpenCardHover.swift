/*
 * Luoto — a fork of Atoll (DynamicIsland)
 * Copyright (C) 2026 amidamaru940 and Luoto contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import Foundation

/// Whether the open card still has the pointer, and what to do when
/// whatever held the island open lets go.
///
/// The card learns that the pointer left from a hover event. Now and then
/// that event never comes (the system's screenshot selection has the
/// pointer, a drag is under way, the card changes shape under a pointer at
/// rest), and the island stayed open for good (02.12.2026). So the hover
/// flag counts only while the pointer is inside the island's window.
enum OpenCardHover {
    /// The hover poll's answer for the open card. `hoverFlag` is the last
    /// hover event, which may be stale; the other three are measured now.
    static func stillInside(
        hoverFlag: Bool,
        pointerInsideWindow: @autoclosure () -> Bool,
        aboveCard: Bool,
        onBandFootprint: Bool
    ) -> Bool {
        (hoverFlag && pointerInsideWindow()) || aboveCard || onBandFootprint
    }

    /// A popover, alert or picker that held the island open is gone: time
    /// to look where the pointer is.
    static func recheckWhenHoldEnds(wasHeld: Bool, isHeld: Bool) -> Bool {
        wasHeld && !isHeld
    }

    enum Next: Equatable {
        /// Closed already, or something still holds it open.
        case nothing
        /// The pointer is on the island: it counts as hovering again.
        case keepOpen
        case close
    }

    /// After a hold ended or a drag was let go. No hover event came while it
    /// lasted, so where the pointer is now decides.
    static func afterRecheck(notchOpen: Bool, held: Bool, pointerInsideWindow: Bool) -> Next {
        guard notchOpen, !held else { return .nothing }
        return pointerInsideWindow ? .keepOpen : .close
    }

    /// Where a pointer at rest counts as on the card after a hold: the
    /// island's window less the clear margin at its sides and the shadow's
    /// room below. There the hover flag is set for it; on the margin it is
    /// not, and the poll lets the card go as it does for a pointer beside it.
    static func cardZone(windowFrame: CGRect, sideInset: CGFloat, bottomPadding: CGFloat) -> CGRect {
        let side = min(max(0, sideInset), windowFrame.width / 2)
        let bottom = min(max(0, bottomPadding), windowFrame.height)
        return CGRect(
            x: windowFrame.minX + side,
            y: windowFrame.minY + bottom,
            width: windowFrame.width - 2 * side,
            height: windowFrame.height - bottom
        )
    }
}
