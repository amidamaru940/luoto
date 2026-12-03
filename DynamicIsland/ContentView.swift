/*
 * Atoll (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * Originally from boring.notch project
 * Modified and adapted for Atoll (DynamicIsland)
 * See NOTICE for details.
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

import AVFoundation
import Combine
import Defaults
import Foundation
import KeyboardShortcuts
import SwiftUI
import SwiftUIIntrospect
import AtollExtensionKit
#if canImport(AppKit)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

@MainActor
struct ContentView: View {
    @Default(.pinnedLyricContext) private var pinnedLyricContext
    @Default(.pinLyricsWhenClosed) private var pinLyricsWhenClosed
    @Default(.enableLyrics) private var enableLyrics
    @EnvironmentObject var vm: DynamicIslandViewModel
    @EnvironmentObject var webcamManager: WebcamManager

    @ObservedObject var coordinator = DynamicIslandViewCoordinator.shared
    @ObservedObject var musicManager = MusicManager.shared
    @ObservedObject var timerManager = TimerManager.shared
    @ObservedObject var reminderManager = ReminderLiveActivityManager.shared
    @ObservedObject var batteryModel = BatteryStatusViewModel.shared
    @ObservedObject var statsManager = StatsManager.shared
    @ObservedObject var recordingManager = ScreenRecordingManager.shared
    @ObservedObject var privacyManager = PrivacyIndicatorManager.shared
    @ObservedObject var doNotDisturbManager = DoNotDisturbManager.shared
    @ObservedObject var lockScreenManager = LockScreenManager.shared
    @ObservedObject private var networkConnectivityManager = NetworkConnectivityManager.shared
    @ObservedObject private var menuBarLayout = MenuBarLayout.shared
    /// Width of the closed-notch content, measured so its left edge can be
    /// compared against the frontmost app's menus. Only the *size* is read --
    /// the offset that follows does not change it, so there is no feedback.
    @State private var closedContentWidth: CGFloat = 0
    /// The closed content's width when not hovered: menu clearance is worked
    /// out from it, so hovering cannot move the island under the pointer.
    @State private var restingClosedContentWidth: CGFloat = 0
    /// The island window's width, as SwiftUI lays it out (it re-evaluates on
    /// every resize, which an NSWindow frame read would not).
    @State private var islandHostWidth: CGFloat = 0
    /// Opened from the closed island on a screen with a notch: where that
    /// island was, as its hit area (`closedNotchHitArea`, wings included,
    /// at the menu-clearance shift it was drawn with). Open, a pointer still
    /// resting there is beside the neck yet on the island it opened, so that
    /// rect counts as the island; it is dropped once the pointer leaves it or
    /// goes down into the panel, after which the menu bar beside the neck is
    /// the menus' again. nil otherwise.
    @State private var openBandFootprint: CGRect?
    /// Closes the island once a drag that opened it has really gone (DragLeavePolicy).
    @State private var dragLeaveWork: DispatchWorkItem?
    @ObservedObject var capsLockManager = CapsLockManager.shared
    @ObservedObject var screenshotManager = ScreenshotShelfManager.shared
    @ObservedObject var extensionLiveActivityManager = ExtensionLiveActivityManager.shared
    @ObservedObject var extensionNotchExperienceManager = ExtensionNotchExperienceManager.shared
    @ObservedObject var localSendService = LocalSendService.shared
    @State private var downloadManager = DownloadManager.shared
    @ObservedObject var shelfState = ShelfStateViewModel.shared
    @ObservedObject private var shelfFlash = ShelfFlashModel.shared
    @ObservedObject private var colorFlash = ColorPickFlash.shared
    /// Only whether Keep Awake is on: observing the manager re-drew this
    /// whole view every second of a timed session (its countdown).
    @State private var keepAwakeActive = CaffeinateManager.shared.isActive
    /// Keep Awake's wings fold where the menus reach the notch
    /// rather than cover them: the last known answer, a start peek,
    /// a held warning, and whether the session is timed (its width).
    @State private var keepAwakeLastCollides: Bool?
    @State private var keepAwakeFitEvidence = KeepAwakeFold.FitEvidence()
    @State private var keepAwakePeeking = false
    @State private var keepAwakePeekTask: Task<Void, Never>?
    @State private var keepAwakeWarningHeld = false
    @State private var keepAwakeLidPhase = LidAwakeController.shared.phase
    @State private var keepAwakeTimed = CaffeinateManager.shared.expiresAt != nil
    /// Keep Awake has the closed island: it never steps aside (F5).
    @State private var keepAwakeOnIsland = false
    /// Sleep, screen off and lock stop the pointer watch (rarely changes).
    @ObservedObject private var activityGate = ActivityGate.shared
    
    @Default(.enableStatsFeature) var enableStatsFeature
    @Default(.showCpuGraph) var showCpuGraph
    @Default(.showMemoryGraph) var showMemoryGraph
    @Default(.showGpuGraph) var showGpuGraph
    @Default(.showNetworkGraph) var showNetworkGraph
    @Default(.showDiskGraph) var showDiskGraph
    @Default(.enableReminderLiveActivity) var enableReminderLiveActivity
    @Default(.enableTimerFeature) var enableTimerFeature
    @Default(.timerDisplayMode) var timerDisplayMode
    @Default(.enableHorizontalMusicGestures) var enableHorizontalMusicGestures
    @Default(.reminderPresentationStyle) var reminderPresentationStyle
    @Default(.timerShowsCountdown) var timerShowsCountdown
    @Default(.timerShowsProgress) var timerShowsProgress
    @Default(.timerProgressStyle) var timerProgressStyle
    @Default(.timerIconColorMode) var timerIconColorMode
    @Default(.timerSolidColor) var timerSolidColor
    @Default(.timerPresets) var timerPresets
    @Default(.showCapsLockLabel) var showCapsLockLabel
    @Default(.capsLockIndicatorTintMode) var capsLockTintMode
    @Default(.enableDoNotDisturbDetection) var enableDoNotDisturbDetection
    @Default(.showDoNotDisturbIndicator) var showDoNotDisturbIndicator
    @Default(.enableScreenRecordingDetection) var enableScreenRecordingDetection
    @Default(.showRecordingIndicator) var showRecordingIndicator
    @Default(.recordingHoverStyle) var recordingHoverStyle
    @Default(.recordingControlMode) var recordingControlMode
    @Default(.enableCapsLockIndicator) var enableCapsLockIndicator
    @Default(.clipboardHistoryPaused) var clipboardHistoryPaused
    @Default(.enableCaffeinate) private var enableCaffeinate
    @Default(.closedIndicatorPriority) var closedIndicatorPriority
    @Default(.closedMusicStyle) var closedMusicStyle
    @Default(.enableExtensionLiveActivities) var enableExtensionLiveActivities
    @Default(.showStandardMediaControls) var showStandardMediaControls
    @Default(.externalDisplayStyle) var externalDisplayStyle
    @Default(.hideNonNotchUntilHover) var hideNonNotchUntilHover
    @Default(.terminalStickyMode) var terminalStickyMode
    
    // Battery settings reactivity
    @Default(.showPowerStatusNotifications) var showPowerStatusNotifications
    @Default(.showChargingBatteryHUD) var showChargingBatteryHUD
    @Default(.showLowBatteryHUD) var showLowBatteryHUD
    @Default(.showFullBatteryHUD) var showFullBatteryHUD
    @Default(.showOnAllDisplays) var showOnAllDisplays
    @Default(.lowBatteryHUDStyle) var lowBatteryHUDStyle
    @Default(.fullBatteryHUDStyle) var fullBatteryHUDStyle
    
    // Dynamic sizing based on view type and graph count with smooth transitions
    var dynamicNotchSize: CGSize {
        let baseSize = openNotchSize

        if isConnectivityHUDVisible,
           let connectivitySize = NetworkConnectivityHUDMetrics.size(
               for: networkConnectivityManager.hudState,
               closedNotchSize: vm.closedNotchSize,
               effectiveClosedNotchHeight: vm.effectiveClosedNotchHeight
           ) {
            return connectivitySize
        }
        
        // When inline sneak peek is active in closed notch, use the wider inline width
        // so the outer maxWidth frame doesn't clip the expanded content
        let airPodsListeningModeSneakActive = vm.notchState == .closed
            && coordinator.sneakPeek.show
            && coordinator.sneakPeek.type == .bluetoothAudio
            && coordinator.sneakPeek.value < 0
            && AirPodsListeningMode.fromHUDSymbol(coordinator.sneakPeek.icon) != nil
        let inlineSneakPeekActive = vm.notchState == .closed
            && (
                coordinator.expandingView.show
                    && (coordinator.expandingView.type == .music || coordinator.expandingView.type == .timer)
                    && Defaults[.sneakPeekStyles] == .inline
                || airPodsListeningModeSneakActive
            )
            && Defaults[.enableSneakPeek]
        if inlineSneakPeekActive {
            let inlineWidth: CGFloat = airPodsListeningModeSneakActive
                ? InlineHUD.airPodsListeningModeWidth(
                    closedNotchWidth: vm.closedNotchSize.width,
                    gestureProgress: gestureProgress
                ) + notchHorizontalPadding * 2
                : 460
            return CGSize(width: max(baseSize.width, inlineWidth), height: baseSize.height)
        }

        if let size = recordingHUDLayout.size(
            closedNotchSize: vm.closedNotchSize,
            effectiveClosedNotchHeight: vm.effectiveClosedNotchHeight
        ) {
            return size
        }
        
        // Handle battery HUD expansion sizing
        if vm.notchState == .closed && 
           coordinator.expandingView.show && 
           coordinator.expandingView.type == .battery &&
           isBatteryHUDVisibleOnCurrentScreen {
            
            if let kind = batteryModel.activeTemporaryHUDKind {
                let style: BatteryNotificationStyle = {
                    switch kind {
                    case .charging: return .compact
                    case .lowBattery: return Defaults[.lowBatteryHUDStyle]
                    case .fullBattery: return Defaults[.fullBatteryHUDStyle]
                    }
                }()
                
                var width = vm.closedNotchSize.width
                var height = vm.effectiveClosedNotchHeight
                
                switch (kind, style) {
                case (.charging, _), (.lowBattery, .compact), (.fullBattery, .compact):
                    width += 2 * BatteryTemporaryActivityView.compactWing(for: kind, batteryLevel: displayedBatteryHUDLevel)
                case (.lowBattery, .standard):
                    width += 100
                    height += 75
                case (.fullBattery, .standard):
                    width += 80
                    height += 70
                }
                
                return CGSize(width: width, height: height)
            }
        }
        
        if let compactHeight = compactHomeHeight(for: coordinator.currentView, layout: Defaults[.islandLayout]) {
            return CGSize(width: baseSize.width, height: compactHeight)
        }

        if coordinator.currentView == .timer {
            return CGSize(width: baseSize.width, height: 250) // Extra height for timer presets
        }
        
        if coordinator.currentView == .notes {
            let preferredHeight = coordinator.notesLayoutState.preferredHeight
            let resolvedHeight = max(baseSize.height, preferredHeight)
            return CGSize(width: baseSize.width, height: resolvedHeight)
        }

        if let tallHeight = tabOpenHeight(for: coordinator.currentView) {
            // Screenshots show a grid, Usage a refresh bar: taller. Clipboard
            // is as tall as what it shows, shorter too.
            let height = coordinator.currentView == .clipboard ? tallHeight : max(baseSize.height, tallHeight)
            return CGSize(width: baseSize.width, height: height)
        }

        if coordinator.currentView == .terminal {
            // Dynamic height: up to terminalMaxHeightFraction of screen, min 300pt
            let screenHeight = NSScreen.main?.visibleFrame.height ?? 800
            let maxFraction = Defaults[.terminalMaxHeightFraction]
            let terminalHeight = min(screenHeight * maxFraction, max(300, screenHeight * maxFraction))
            return CGSize(width: baseSize.width, height: terminalHeight)
        }

        if coordinator.currentView == .extensionExperience {
            if let preferredHeight = extensionTabPreferredHeight(baseSize: baseSize) {
                return CGSize(width: baseSize.width, height: preferredHeight)
            }
            return baseSize
        }

        guard coordinator.currentView == .stats else {
            return inlineLyricsAdjustedNotchSize(
                from: baseSize,
                isHomeTabActive: coordinator.currentView == .home && vm.notchState == .open
            )
        }
        
        let rows = statsRowCount()
        if rows <= 1 {
            return baseSize
        }
        
        let additionalRows = max(rows - 1, 0)
        let extraHeight = CGFloat(additionalRows) * statsAdditionalRowHeight
        return CGSize(width: baseSize.width, height: baseSize.height + extraHeight)
    }
    

    @State private var hoverTask: Task<Void, Never>?
    /// Follows the pointer on the closed notch to open it when it stops
    /// there (`IslandHoverIntent`); a reference, so moves redraw nothing.
    @State private var hoverIntentWatch = IslandHoverIntentWatch()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false
    @State private var lastHapticTime: Date = Date()
    @State private var hoverClickMonitor: Any?
    @State private var hoverClickLocalMonitor: Any?
    /// Pointer-move monitors for "hide until hover", where the island is off screen.
    @State private var hiddenIslandPointerMonitors: [Any] = []
    /// The pointer is over the drawn island (SwiftUI hover), as opposed to
    /// only in its hit area's strip below it.
    @State private var pointerOverIslandView = false
    /// The flag above was set for a pointer at rest after a hold
    /// (`recheckHoverAfterHold`), not by a hover event.
    @State private var hoverFlagAssumed = false
    @State private var stickyTerminalClickMonitor: Any?
    @State private var hiddenEdgeHoverPollingTask: Task<Void, Never>?
    @State private var isHoveringClosedMusicWaveformControl: Bool = false

    @State private var gestureProgress: CGFloat = .zero
    @State private var skipGestureActiveDirection: MusicManager.SkipDirection?
    @State private var isMusicControlWindowVisible = false
    @State private var pendingMusicControlTask: Task<Void, Never>?
    @State private var musicControlHideTask: Task<Void, Never>?
    @State private var musicControlVisibilityDeadline: Date?
    @State private var isMusicControlWindowSuppressed = false
    @State private var hasPendingMusicControlSync = false
    @State private var pendingMusicControlForceRefresh = false
    @State private var musicControlSuppressionTask: Task<Void, Never>?

    @State private var haptics: Bool = false

    @Namespace var albumArtNamespace

    @Default(.useMusicVisualizer) var useMusicVisualizer
    @Default(.musicControlWindowEnabled) var musicControlWindowEnabled
    @Default(.showNotHumanFace) var showNotHumanFace
    @Default(.useModernCloseAnimation) var useModernCloseAnimation

    private static let musicControlLogFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()

    private func logMusicControlEvent(_ message: String) {
#if DEBUG
        let timestamp = Self.musicControlLogFormatter.string(from: Date())
        print("[MusicControl] \(timestamp): \(message)")
#endif
    }

    private func runAfter(_ delay: TimeInterval, _ action: @escaping @Sendable @MainActor () -> Void) {
        guard delay >= 0 else { return }
        Task { @MainActor in
            let nanoseconds = UInt64(delay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanoseconds)
            action()
        }
    }

    private func requestMusicControlWindowSyncIfHidden(forceRefresh: Bool = false, delay: TimeInterval = 0) {
        guard !isMusicControlWindowVisible else { return }
        enqueueMusicControlWindowSync(forceRefresh: forceRefresh, delay: delay)
    }
    private var dynamicNotchResizeAnimation: Animation? {
        nil
    }
    
    private let zeroHeightHoverPadding: CGFloat = 10
    private let statsAdditionalRowHeight: CGFloat = statsSecondRowContentHeight + statsGridSpacingHeight
    private let musicControlPauseGrace: TimeInterval = 5
    private let musicControlResumeDelay: TimeInterval = 0.24

    // MARK: - Tab switch direction for smooth transitions
    
    private var tabSwitchTransition: AnyTransition {
        if coordinator.tabSwitchForward {
            return .asymmetric(
                insertion: .move(edge: .trailing).combined(with: .opacity),
                removal: .move(edge: .leading).combined(with: .opacity)
            )
        } else {
            return .asymmetric(
                insertion: .move(edge: .leading).combined(with: .opacity),
                removal: .move(edge: .trailing).combined(with: .opacity)
            )
        }
    }
    
    private var standardMediaControlsActive: Bool {
        showStandardMediaControls
    }

    private var closedMusicContentEnabled: Bool {
        ClosedMusicStyle.closedMusicContentEnabled(
            standardMediaControls: showStandardMediaControls,
            style: closedMusicStyle
        )
    }

    private var isMusicHUDDeferredAfterUnlock: Bool {
        lockScreenManager.shouldDelayPostUnlockMusicHUD
    }

    private var interactionsEnabled: Bool {
        !lockScreenManager.isLocked
    }

    private var isIslandMode: Bool {
        isDynamicIslandMode
    }

    private var notchHorizontalPadding: CGFloat {
        guard vm.notchState == .open else {
            return activeCornerRadiusInsets.closed.bottom
        }
        if Defaults[.cornerRadiusScaling] {
            return activeCornerRadiusInsets.opened.top - 5
        }
        return activeCornerRadiusInsets.opened.bottom - 5
    }

    private var bodyHoverAreaPadding: CGFloat {
        if vm.notchState == .open && Defaults[.extendHoverArea] {
            return 0
        }
        return vm.effectiveClosedNotchHeight == 0 ? zeroHeightHoverPadding : 0
    }

    private var notchBottomPadding: CGFloat {
        currentShadowPadding + bodyHoverAreaPadding
    }

    private var pillTopOffset: CGFloat {
        isIslandMode ? dynamicIslandTopOffset : 0
    }

    private func closedMusicPairingEligible(hasActiveMusicSnapshot: Bool) -> Bool {
        isClosedMusicPairingEligible(
            notchState: vm.notchState,
            hasActiveMusicSnapshot: hasActiveMusicSnapshot,
            musicLiveActivityEnabled: coordinator.musicLiveActivityEnabled,
            closedMusicContentEnabled: closedMusicContentEnabled,
            hideOnClosed: vm.hideOnClosed,
            isLocked: lockScreenManager.isLocked,
            isDeferredAfterUnlock: isMusicHUDDeferredAfterUnlock
        )
    }

    private var closedLiveActivitySwapTransition: AnyTransition {
        .asymmetric(
            insertion: .opacity
                .combined(with: .scale(scale: 0.965, anchor: .center))
                .animation(.spring(response: 0.34, dampingFraction: 0.88)),
            removal: .opacity
                .combined(with: .scale(scale: 0.92, anchor: .center))
                .animation(.smooth(duration: 0.22))
        )
    }
    
    private var activeCornerRadiusInsets: (opened: (top: CGFloat, bottom: CGFloat), closed: (top: CGFloat, bottom: CGFloat)) {
        cornerRadiusInsets
    }
    
    private var currentShadowPadding: CGFloat {
        notchShadowPaddingStandard
    }

    /// The menu-bar band the open island leaves to the menus on this screen
    /// (`OpenIslandNeck`); 0 on a screen without a notch.
    private var neckBandHeight: CGFloat {
        OpenIslandNeck.bandHeight(forScreenNamed: currentScreenName)
    }

    /// How far the open layout starts below the screen edge: the band,
    /// where only the neck is drawn. 0 while closed.
    private var openNeckBand: CGFloat {
        vm.notchState == .open ? neckBandHeight : 0
    }

    private var currentNotchShape: NotchShape {
        currentNotchShape(neckTopInset: 0)
    }

    /// `neckTopInset`: how far the shape's rect starts above the screen edge
    /// (the hit shape spans the window's top bleed too).
    private func currentNotchShape(neckTopInset: CGFloat) -> NotchShape {
        let topRadius = (vm.notchState == .open && Defaults[.cornerRadiusScaling])
            ? activeCornerRadiusInsets.opened.top
            : activeCornerRadiusInsets.closed.top
        let bottomRadius = (vm.notchState == .open && Defaults[.cornerRadiusScaling])
            ? activeCornerRadiusInsets.opened.bottom
            : activeCornerRadiusInsets.closed.bottom
        return NotchShape(
            topCornerRadius: topRadius,
            bottomCornerRadius: bottomRadius,
            neck: OpenIslandNeck.neck(
                closedNotchWidth: vm.closedNotchSize.width,
                bandHeight: neckBandHeight,
                isOpen: vm.notchState == .open,
                topInset: neckTopInset
            )
        )
    }

    /// Whether the current screen should render as a Dynamic Island pill
    /// rather than the standard notch shape. Always false on physical notch screens.
    private var isDynamicIslandMode: Bool {
        shouldUseDynamicIslandMode(for: currentScreenName)
    }

    private var currentScreenName: String {
        vm.screen ?? coordinator.selectedScreen
    }

    /// Whether the current screen lacks a physical notch.
    private var isNonNotchScreen: Bool {
        guard let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName }) else {
            return true
        }
        return screen.safeAreaInsets.top <= 0
    }

    /// Whether the global sneak peek is visible on this specific screen.
    private var isSneakPeekVisibleOnCurrentScreen: Bool {
        guard coordinator.sneakPeek.show else { return false }
        guard Defaults[.showOnAllDisplays] else { return true }
        guard let targetScreenName = coordinator.sneakPeek.targetScreenName else { return true }
        return currentScreenName == targetScreenName
    }

    /// Whether the notch/island should hide off-screen when closed on a non-notch display.
    /// Temporarily reveals the notch when a sneakPeek HUD (volume, brightness, music, etc.) is active.
    private var shouldHideUntilHover: Bool {
        hideNonNotchUntilHover
            && isNonNotchScreen
            && vm.notchState == .closed
            && !isSneakPeekVisibleOnCurrentScreen
            && !isConnectivityHUDVisible
    }

    private var isConnectivityHUDVisible: Bool {
        NetworkConnectivityHUDMetrics.isPresented(
            state: networkConnectivityManager.hudState,
            notchState: vm.notchState,
            hideOnClosed: vm.hideOnClosed,
            isLocked: lockScreenManager.isLocked
        )
    }

    /// Whether the fallback top-edge hover detector should run.
    /// This is only needed when the notch is fully hidden off-screen and
    /// regular `.onHover` hit-testing may not trigger reliably.
    private var shouldUseHiddenEdgeHoverPolling: Bool {
        shouldHideUntilHover && !lockScreenManager.isLocked
    }
    
    /// Whether the LocalSend live activity should be shown
    private var localSendLiveActivityActive: Bool {
        localSendService.isSending || 
        localSendService.transferState == .completed ||
        isLocalSendFailedOrRejected
    }
    
    private var isLocalSendFailedOrRejected: Bool {
        if case .failed = localSendService.transferState { return true }
        if case .rejected = localSendService.transferState { return true }
        return false
    }

    /// Pill shape for Dynamic Island mode with animated corner radius transitions.
    private var currentPillShape: DynamicIslandPillShape {
        let radius: CGFloat
        if vm.notchState == .open {
            radius = dynamicIslandPillCornerRadiusInsets.opened
        } else {
            // Use half the closed height for a true capsule shape
            radius = max(vm.closedNotchSize.height / 2, dynamicIslandPillCornerRadiusInsets.closed)
        }
        return DynamicIslandPillShape(cornerRadius: radius)
    }

    private var isBatteryHUDVisibleOnCurrentScreen: Bool {
        guard coordinator.expandingView.show, coordinator.expandingView.type == .battery else { return false }
        guard showPowerStatusNotifications else { return false }
        guard batteryModel.activeTemporaryHUDKind != nil else { return false }
        if showOnAllDisplays { return true }
        guard let targetScreenName = batteryModel.activeTemporaryHUDTargetScreenName else { return true }
        return currentScreenName == targetScreenName
    }

    private var isCurrentScreenExpansionVisible: Bool {
        guard coordinator.expandingView.show else { return false }
        if coordinator.expandingView.type == .battery {
            return isBatteryHUDVisibleOnCurrentScreen
        }
        return true
    }

    private var currentScreenExpansionType: SneakContentType? {
        isCurrentScreenExpansionVisible ? coordinator.expandingView.type : nil
    }

    private var hasActiveMusicSnapshotForClosedPairing: Bool {
        if musicManager.isPlaying { return true }

        let hasMusicMetadata = !musicManager.songTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !musicManager.artistName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return !musicManager.isPlayerIdle && hasMusicMetadata
    }

    private var recordingLiveActivityVisibleOnClosedNotch: Bool {
        recordingHUDLayout.isVisible
    }

    private var recordingHUDLayout: RecordingHUDLayout {
        makeRecordingHUDLayout(
            notchState: vm.notchState,
            screenRecordingDetectionEnabled: enableScreenRecordingDetection,
            showRecordingIndicator: showRecordingIndicator,
            hideOnClosed: vm.hideOnClosed,
            isRecording: recordingManager.isRecording,
            closedMusicPairingEligible: closedMusicPairingEligible(
                hasActiveMusicSnapshot: hasActiveMusicSnapshotForClosedPairing
            ),
            recordingControlMode: recordingControlMode,
            canStopFromHUD: recordingManager.shouldShowStopControlsInHUD,
            recordingHoverStyle: recordingHoverStyle,
            suppressHoverExpansion: recordingManager.isScreenSharingAppActive,
            expanded: isHovering
        )
    }

    private var recordingHUDDefaultExpandedOnHover: Bool {
        recordingHUDLayout.showsDefaultExpansion
    }

    private var recordingHUDInlineExpandedOnHover: Bool {
        recordingHUDLayout.showsInlineExpansion
    }

    private var recordingHUDExtraWidth: CGFloat {
        recordingHUDLayout.extraWidth
    }

    private var recordingHUDExtraHeight: CGFloat {
        recordingHUDLayout.extraHeight
    }

    private var displayedBatteryHUDLevel: Int {
        let resolvedLevel = batteryModel.activeTemporaryHUDLevelOverride
            ?? Int(batteryModel.levelBattery.rounded())
        return min(max(resolvedLevel, 0), 100)
    }

    private var displayedBatteryHUDUsesLowPowerMode: Bool {
        batteryModel.activeTemporaryHUDLowPowerModeOverride ?? batteryModel.isInLowPowerMode
    }


    private var activeClosedBatterySurfaceShape: AnyShape? {
        guard vm.notchState == .closed else { return nil }
        guard isBatteryHUDVisibleOnCurrentScreen else { return nil }
        guard let kind = batteryModel.activeTemporaryHUDKind else { return nil }

        if isDynamicIslandMode {
            let radius = dynamicIslandPillCornerRadiusInsets.opened
            return AnyShape(DynamicIslandPillShape(cornerRadius: radius))
        } else {
            let topRadius = activeCornerRadiusInsets.closed.top
            let bottomRadius: CGFloat = {
                switch resolvedBatteryNotificationStyle(for: kind) {
                case .compact:
                    return activeCornerRadiusInsets.closed.bottom
                case .standard:
                    return kind == .fullBattery ? 36 : 40
                }
            }()
            return AnyShape(NotchShape(topCornerRadius: topRadius, bottomCornerRadius: bottomRadius))
        }
    }

    private var activeClosedRecordingSurfaceShape: AnyShape? {
        guard recordingHUDDefaultExpandedOnHover else { return nil }

        if isDynamicIslandMode {
            return AnyShape(DynamicIslandPillShape(cornerRadius: dynamicIslandPillCornerRadiusInsets.opened))
        }

        return AnyShape(
            NotchShape(
                topCornerRadius: activeCornerRadiusInsets.closed.top,
                bottomCornerRadius: 40
            )
        )
    }

    private func resolvedBatteryNotificationStyle(for kind: BatteryTemporaryHUDKind) -> BatteryNotificationStyle {
        switch kind {
        case .charging:
            return .compact
        case .lowBattery:
            return lowBatteryHUDStyle
        case .fullBattery:
            return fullBatteryHUDStyle
        }
    }


    /// Resolves the clip/content shape per-screen: pill on non-notch screens
    /// when dynamic island mode is active, standard notch shape otherwise.
    private var resolvedClipShape: AnyShape {
        resolvedClipShape(neckTopInset: 0)
    }

    /// The hover and hit shape. It is laid over the window's top bleed as
    /// well, so the open neck's band is measured from there: the panel takes
    /// the pointer only below the menu bar, as it is drawn.
    private var resolvedHitShape: AnyShape {
        if showsOpenCard {
            return AnyShape(IslandCardHitShape(
                notchWidth: OpenIslandNeck.outerWidth(closedNotchWidth: vm.closedNotchSize.width),
                cardTop: notchTopScreenBleedAmount + IslandCard.top(bandHeight: neckBandHeight),
                sideInset: openCardSideInset,
                cornerRadius: openCardCornerRadius
            ))
        }
        return resolvedClipShape(neckTopInset: isIslandMode ? 0 : notchTopScreenBleedAmount)
    }

    /// Open on a screen with a notch, the island is a card under the menu
    /// bar (`IslandCard`); on other screens it opens as before.
    private var showsOpenCard: Bool {
        vm.notchState == .open && neckBandHeight > 0
    }

    /// The card's sides sit where the panel's did, so its content keeps its place.
    private var openCardSideInset: CGFloat {
        Defaults[.cornerRadiusScaling] ? activeCornerRadiusInsets.opened.top : activeCornerRadiusInsets.closed.top
    }

    private var openCardCornerRadius: CGFloat {
        Defaults[.cornerRadiusScaling] ? activeCornerRadiusInsets.opened.bottom : activeCornerRadiusInsets.closed.bottom
    }

    private func resolvedClipShape(neckTopInset: CGFloat) -> AnyShape {
        if isConnectivityHUDVisible {
            if isDynamicIslandMode {
                let radius: CGFloat = networkConnectivityManager.hudState == .noConnection ? 40 : 24
                return AnyShape(DynamicIslandPillShape(cornerRadius: radius))
            }
            let bottomRadius: CGFloat = networkConnectivityManager.hudState == .noConnection ? 40 : 20
            return AnyShape(
                NotchShape(
                    topCornerRadius: activeCornerRadiusInsets.closed.top,
                    bottomCornerRadius: bottomRadius
                )
            )
        }
        if let activeClosedRecordingSurfaceShape {
            return activeClosedRecordingSurfaceShape
        }
        if let activeClosedBatterySurfaceShape {
            return activeClosedBatterySurfaceShape
        }
        if isDynamicIslandMode {
            return AnyShape(currentPillShape)
        }
        return AnyShape(currentNotchShape(neckTopInset: neckTopInset))
    }

    var body: some View {
        installRootLifecycleHandlers(on: rootBodyView)
    }

    /// How far past the island's frame the menu-bar mask lets the open
    /// shadow through (sides and bottom; the shadow's radius is 10).
    private static let shadowMaskOverhang: CGFloat = 60

    /// The anti-gap fill above the screen edge: the island's width, or open
    /// on a screen with a notch the neck's (the closed island at rest), so
    /// nothing of the island lies over the menu bar beside the neck.
    private var topBleedFillWidth: CGFloat? {
        openNeckBand > 0
            ? OpenIslandNeck.outerWidth(closedNotchWidth: vm.closedNotchSize.width)
            : nil
    }

    /// The open island's shadow, on a layer of its own behind the island, so
    /// that only the shadow is masked and only while open. Beside the neck
    /// it must not reach the menu bar: the titles there stay as they are and
    /// get their clicks (a pixel that is not fully transparent keeps the
    /// click). The mask passes it below the menu bar only (all of it without
    /// a notch) and cuts the island's own shape out of this layer, so it
    /// adds only the shadow: the island draws itself over it, as when the
    /// shadow was cast by the island. Closed it is fully transparent, which
    /// SwiftUI does not draw: no shadow and no mask pass, also while the
    /// closed island animates (the music visualiser); open, it is cast by a
    /// still shape, not by the panel's changing content.
    private var openIslandShadow: some View {
        let topInset = isIslandMode ? 0 : notchTopScreenBleedAmount
        return resolvedClipShape
            .fill(.black)
            .padding(.top, topInset)
            .shadow(color: .black.opacity(0.6), radius: Defaults[.cornerRadiusScaling] ? 10 : 5)
            .mask(alignment: .top) {
                ZStack(alignment: .top) {
                    Rectangle()
                        .padding(.top, neckBandHeight > 0
                            ? topInset + neckBandHeight
                            : -Self.shadowMaskOverhang)
                        .padding([.horizontal, .bottom], -Self.shadowMaskOverhang)
                    resolvedClipShape
                        .padding(.top, topInset)
                        .blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            // No shadow on the closed island in any state, hover included.
            .opacity(vm.notchState == .open && Defaults[.enableShadow] ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    /// The closed island, the open card above it on a screen with a notch,
    /// and the plain notch under both while the card is open. The card and
    /// the closed island cross-fade in place (`IslandCard`): nothing drops
    /// out of the notch and nothing grows into the menu bar.
    private var mainLayoutBase: some View {
        ZStack(alignment: .top) {
            if showsOpenCard {
                // Comes and goes with the card: under the closed island, which
                // is back at once on close, nothing shows between them.
                openCardNotch
                    .transition(.identity)
            }
            if !showsOpenCard {
                islandLayout
                    .transition(neckBandHeight > 0
                        ? IslandCard.closedIslandTransition(steppedAside: menuBarClearanceOffset != 0)
                        : .identity)
            }
            if showsOpenCard {
                openCardLayout
                    .transition(IslandCard.cardTransition(reduceMotion: reduceMotion))
            }
        }
        // Closing with a notch, nothing animates: the card's own animations
        // kept the removed card on screen, empty and black.
        .modifier(IslandCard.SettlesAtOnce(
            active: neckBandHeight > 0,
            closing: vm.notchState == .closed,
            value: vm.notchState
        ))
    }

    /// The notch while the card is open: the closed island at rest, black on
    /// the camera housing, so the pointer resting there is still on the island.
    private var openCardNotch: some View {
        let width = OpenIslandNeck.outerWidth(closedNotchWidth: vm.closedNotchSize.width)
        return NotchShape(
            topCornerRadius: activeCornerRadiusInsets.closed.top,
            bottomCornerRadius: activeCornerRadiusInsets.closed.bottom
        )
        .fill(.black)
        .frame(width: width, height: vm.effectiveClosedNotchHeight)
        .padding(.top, notchTopScreenBleedAmount)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(.black)
                .frame(width: width, height: notchTopScreenBleedAmount)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The open island as a card under the menu bar. Its shadow is cast by
    /// a still shape and kept below the menu bar, where the titles beside
    /// the notch keep their clicks. Type-erased: with the island's layout in
    /// the body twice, the Release (whole-module) build crashed the Swift
    /// 6.4 compiler lowering ContentView's type.
    private var openCardLayout: AnyView {
        let shape = IslandCardShape(sideInset: openCardSideInset, cornerRadius: openCardCornerRadius)
        return AnyView(NotchLayout()
            .frame(alignment: .top)
            .padding(.horizontal, notchHorizontalPadding)
            .padding([.horizontal, .bottom], 12)
            .background(.black)
            .clipShape(shape)
            .background {
                shape
                    .fill(.black)
                    .shadow(color: .black.opacity(0.6), radius: Defaults[.cornerRadiusScaling] ? 10 : 5)
                    // From the card's top edge down: the gap above it stays
                    // fully transparent, so a click there reaches the app.
                    .mask {
                        Rectangle()
                            .padding([.horizontal, .bottom], -Self.shadowMaskOverhang)
                    }
                    .opacity(Defaults[.enableShadow] ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .padding(.top, notchTopScreenBleedAmount + IslandCard.top(bandHeight: neckBandHeight))
            .accessibilityIdentifier("AtollNotch"))
    }

    private var islandLayout: some View {
        NotchLayout()
            .frame(alignment: .top)
            // Open on a screen with a notch, the layout starts below the menu
            // bar; in the band above it the shape keeps only the neck.
            .padding(.top, openNeckBand)
            // Connectivity HUD metrics already describe the complete surface.
            // Applying the regular closed-notch inset here makes that surface
            // wider than both the root view and its NSWindow, clipping both sides.
            .padding(.horizontal, isConnectivityHUDVisible ? 0 : notchHorizontalPadding)
            .padding([.horizontal, .bottom], vm.notchState == .open ? 12 : 0)
            .background(.black)
            .clipShape(resolvedClipShape)
            // Keep the anti-gap fill outside the clipped notch. The window sits
            // this far above screen.maxY, so placing the spacer after clipShape
            // leaves the notch's top corners anchored to the visible screen edge.
            .padding(.top, isIslandMode ? 0 : notchTopScreenBleedAmount)
            .overlay(alignment: .top) {
                if !isIslandMode {
                    Rectangle()
                        .fill(.black)
                        .frame(width: topBleedFillWidth, height: notchTopScreenBleedAmount)
                }
            }
            .compositingGroup()
            .background(alignment: .top) { openIslandShadow }
            // Extra horizontal inset for Dynamic Island mode so the shadow
            // is not clipped by the outer frame constraint
            .padding(.horizontal, isIslandMode ? dynamicIslandShadowInset : 0)
            .padding(.bottom, isIslandMode ? dynamicIslandShadowInset : 0)
            .padding(.top, pillTopOffset)
            .accessibilityIdentifier("AtollNotch")
    }

    private var configuredMainLayout: some View {
        mainLayoutBase
            .conditionalModifier(!useModernCloseAnimation) { view in
                let hoverAnimation = Animation.bouncy.speed(1.2)
                let notchStateAnimation = Animation.spring(response: 0.42, dampingFraction: 1.0, blendDuration: 0)
                return view
                    .animation(hoverAnimation, value: isHovering)
                    .animation(notchStateAnimation, value: vm.notchState)
                    .animation(.smooth, value: gestureProgress)
                    .transition(.blurReplace.animation(.interactiveSpring(dampingFraction: 1.2)))
            }
            .conditionalModifier(useModernCloseAnimation) { view in
                let hoverAnimation = Animation.bouncy.speed(1.2)
                let openAnimation = Animation.spring(response: 0.42, dampingFraction: 1.0, blendDuration: 0)
                let closeAnimation = Animation.spring(response: 0.45, dampingFraction: 1.0, blendDuration: 0)
                let notchAnimation = vm.notchState == .open ? openAnimation : closeAnimation
                return view
                    .animation(hoverAnimation, value: isHovering)
                    .animation(notchAnimation, value: vm.notchState)
                    .animation(.smooth, value: gestureProgress)
            }
            // Keep Awake's wings fold into the notch and come out of it on a
            // spring with no overshoot (M1, M2); with Reduce Motion at once (M3).
            .animation(reduceMotion ? nil : DS.spring, value: keepAwakeActive && keepAwakeWingsShown)
            .conditionalModifier(interactionsEnabled) { view in
                view
                    .contentShape(resolvedHitShape)
                    .onHover { hovering in
                        pointerOverIslandView = hovering
                        hoverFlagAssumed = false
                        handleHover(hovering)
                    }
                    .onTapGesture {
                        guard !isConnectivityHUDVisible else { return }
                        guard !recordingOpenGestureLocked else { return }
                        if handleClosedMusicWaveformTapIfNeeded() {
                            return
                        }
                        if vm.notchState == .closed && Defaults[.enableHaptics] {
                            triggerHapticIfAllowed()
                        }
                        openNotch()
                    }
                    .conditionalModifier(Defaults[.enableGestures]) { view in
                        view
                            .panGesture(direction: .down) { translation, phase in
                                handleDownGesture(translation: translation, phase: phase)
                            }
                            .panGesture(direction: .left) { translation, phase in
                                handleSkipGesture(direction: .forward, translation: translation, phase: phase)
                            }
                            .panGesture(direction: .right) { translation, phase in
                                handleSkipGesture(direction: .backward, translation: translation, phase: phase)
                            }
                    }
            }
            .conditionalModifier((Defaults[.closeGestureEnabled] || Defaults[.reverseScrollGestures]) && Defaults[.enableGestures] && interactionsEnabled) { view in
                view
                    .panGesture(direction: .up) { translation, phase in
                        handleUpGesture(translation: translation, phase: phase)
                    }
            }
            // Shadow bottom padding and hide-until-hover offset applied AFTER
            // interaction modifiers so .contentShape / .onHover only covers
            // the actual notch content, not the shadow clearance below it.
            .padding(.bottom, notchBottomPadding)
            // Menu-bar clearance shifts the whole surface: black fill, clip,
            // shadow and hit shape. Shifting only the content row (upstream)
            // left the black shape centred, so the content was clipped on the
            // right and an empty black wing still covered the menus on the
            // left. A connectivity HUD stays centred on the physical notch:
            // its transparent middle lane is what keeps both wings visible.
            .offset(
                x: isConnectivityHUDVisible ? 0 : menuBarClearanceOffset,
                y: shouldHideUntilHover && !isHovering
                    ? -(vm.closedNotchSize.height + pillTopOffset + currentShadowPadding + 10)
                    : 0
            )
            // Keyed to the closed island's place, not to the offset: it slides
            // when that place moves, but opening and closing do not slide the
            // surface between it and the centre (the card stands centred, the
            // closed island comes back in its place).
            .animation(.smooth(duration: 0.25), value: closedMenuBarClearanceOffset)
            .onAppear(perform: {
                if coordinator.firstLaunch && !isConnectivityHUDVisible {
                    // Single open during first launch; closeHello() handles the timed close.
                    runAfter(1) {
                        openNotch()
                    }
                }
            })
            .onChange(of: vm.notchState) { _, newState in
                // Update smart monitoring based on notch state
                if enableStatsFeature {
                    let currentViewString = coordinator.currentView == .stats ? "stats" : "other"
                    statsManager.updateMonitoringState(
                        notchIsOpen: newState == .open,
                        currentView: currentViewString
                    )
                }

                // Reset hover state when notch state changes
                if newState == .closed && isHovering {
                    withAnimation {
                        isHovering = false
                    }
                }
                if newState != .closed {
                    isHoveringClosedMusicWaveformControl = false
                    hoverIntentWatch.stop()
                }
                if newState == .closed {
                    openBandFootprint = nil
                    removeStickyTerminalClickMonitor()
                } else {
                    // Install the outside-click monitor for terminal opens that don't
                    // change `currentView` (e.g. shortcut re-opening with the terminal
                    // tab already selected, where the cursor never enters the notch).
                    syncStickyTerminalOutsideClickMonitor()
                }
            }
            .onChange(of: vm.isAutoCloseSuppressed || hasAnyActivePopovers()) { wasHeld, isHeld in
                // Any popover, alert or picker that held the island open:
                // the pointer may have left while it was up, and no hover
                // event says so afterwards.
                if OpenCardHover.recheckWhenHoldEnds(wasHeld: wasHeld, isHeld: isHeld) {
                    recheckHoverAfterHold()
                }
            }
            .onChange(of: vm.shouldRecheckHover) { _, _ in
                recheckHoverAfterHold()
            }
            .onReceive(NotificationCenter.default.publisher(for: .sharingDidFinish)) { _ in
                recheckHoverAfterHold()
            }
            .onChange(of: coordinator.sneakPeek.show) { _, sneakPeekShowing in
                // When a sneak peek ends under the pointer, the pointer may
                // open the island as usual: by stopping on the notch (not by
                // resting on a wing or passing by, and never with "Open only
                // by click").
                if !sneakPeekShowing {
                    runAfter(0.2) {
                        if isHovering && vm.notchState == .closed && interactionsEnabled
                            && !coordinator.isHoverOpenSuppressed
                            && IslandOpening.opensOnHover(openNotchOnHover: Defaults[.openNotchOnHover]) {
                            startHoverIntentWatch()
                        }
                    }
                }
            }
            .onChange(of: coordinator.currentView) { _, newValue in
                if enableStatsFeature {
                    let currentViewString = newValue == .stats ? "stats" : "other"
                    statsManager.updateMonitoringState(
                        notchIsOpen: vm.notchState == .open,
                        currentView: currentViewString
                    )
                }
                syncStickyTerminalOutsideClickMonitor()
            }
            .sensoryFeedback(.alignment, trigger: haptics)
            .contextMenu {
                Button("Settings") {
                    SettingsWindowController.shared.showWindow()
                }
//                Button("Edit") { // Doesnt work....
//                    let dn = DynamicNotch(content: EditPanelView())
//                    dn.toggle()
//                }
//                #if DEBUG
//                .disabled(false)
//                #else
//                .disabled(true)
//                #endif
//                .keyboardShortcut("E", modifiers: .command)
            }
    }

    private var rootBodyView: some View {
        ZStack(alignment: .top) {
            configuredMainLayout
        }
        .frame(
            maxWidth: (dynamicNotchSize.width + (vm.notchState == .open ? 24 : 0) + (isDynamicIslandMode ? dynamicIslandShadowInset * 2 : 0)).rounded(),
            maxHeight: (dynamicNotchSize.height + (vm.notchState == .open ? 12 : 0) + (showsOpenCard ? IslandCard.top(bandHeight: neckBandHeight) : openNeckBand) + (isIslandMode ? 0 : notchTopScreenBleedAmount) + (isDynamicIslandMode ? dynamicIslandTopOffset + dynamicIslandShadowInset * 2 : currentShadowPadding)).rounded(),
            alignment: .top
        )
        .animation(nil, value: vm.notchState)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            GeometryReader { geo in
                Color.clear
                    .onAppear { islandHostWidth = geo.size.width }
                    .onChange(of: geo.size.width) { _, width in islandHostWidth = width }
            }
        }
        .environmentObject(privacyManager)
        .background(dragDetector)
        .environmentObject(vm)
        .environmentObject(webcamManager)
    }

    private func installRootLifecycleHandlers<Content: View>(on view: Content) -> some View {
        installSecondaryRootLifecycleHandlers(
            on: installPrimaryRootLifecycleHandlers(on: view)
        )
    }

    private func installPrimaryRootLifecycleHandlers<Content: View>(on view: Content) -> some View {
        view
            .onAppear {
                isMusicControlWindowSuppressed = vm.notchState != .closed
                    || lockScreenManager.isLocked
                    || isMusicHUDDeferredAfterUnlock
                if musicManager.isPlaying || !musicManager.isPlayerIdle {
                    clearMusicControlVisibilityDeadline()
                }
                if let deadline = musicControlVisibilityDeadline, Date() > deadline {
                    clearMusicControlVisibilityDeadline()
                }
                enqueueMusicControlWindowSync(forceRefresh: true)
                syncHiddenIslandPointerMonitor()
                // Deterministic teardown for borderless panels (`.onDisappear` is
                // unreliable); the window-cleanup path calls this before closing.
                vm.onViewTeardown = { performViewTeardown() }
            }
            .onChange(of: terminalStickyMode) { _, _ in
                syncStickyTerminalOutsideClickMonitor()
            }
            .onChange(of: activityGate.state.userPresent) { _, present in
                if !present { cancelKeepAwakePeek() }
                syncHiddenIslandPointerMonitor()
            }
            .onReceive(CaffeinateManager.shared.$isActive.removeDuplicates()) { active in
                let peeks = KeepAwakeFold.peeksOnStart(
                    wasActive: keepAwakeActive,
                    isActive: active,
                    seen: vm.notchState == .closed && !lockScreenManager.isLocked && activityGate.state.userPresent,
                    replacedSession: CaffeinateManager.shared.lastActivationReplacedSession
                )
                keepAwakeActive = active
                // Only Keep Awake folds when an app's menus change under it.
                menuBarLayout.setWatchesWindows(active)
                if peeks {
                    startKeepAwakePeek()
                } else if !active {
                    cancelKeepAwakePeek()
                    keepAwakeWarningHeld = false
                }
            }
            .onReceive(CaffeinateManager.shared.$expiresAt.map { $0 != nil }.removeDuplicates()) { timed in
                keepAwakeTimed = timed
            }
            .onReceive(LidAwakeController.shared.$phase.removeDuplicates()) { phase in
                if KeepAwakeFold.holdsWarning(from: keepAwakeLidPhase, to: phase), vm.notchState == .closed {
                    keepAwakeWarningHeld = true
                } else if !KeepAwakeLiveActivity.needsAttention(phase) {
                    keepAwakeWarningHeld = false
                }
                keepAwakeLidPhase = phase
            }
            .onChange(of: menuBarLayout.measurement, initial: true) { _, measurement in
                applyKeepAwakeScan(measurement)
                logKeepAwakeDecision("measured")
            }
            .onChange(of: keepAwakeCollides) { _, collides in
                // Anything that makes the island touch the menus folds it at
                // once: another screen, a wider timed session, the notch size.
                // Coming out again still waits for two roomy scans.
                if collides == true {
                    keepAwakeLastCollides = true
                    keepAwakeFitEvidence = KeepAwakeFold.FitEvidence()
                }
            }
            .onChange(of: keepAwakeWingsShown) { _, _ in
                logKeepAwakeDecision("shown")
            }
            .onChange(of: shouldHideUntilHover) { _, _ in
                syncHiddenIslandPointerMonitor()
            }
            .onChange(of: vm.notchState) { _, state in
                syncHiddenIslandPointerMonitor()
                if state == .open {
                    // The footprint is looked at on events, this among them.
                    MemoryUsageMonitor.shared.checkNow()
                    suppressMusicControlWindowUpdates()
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                } else {
                    releaseMusicControlWindowUpdates(after: musicControlResumeDelay)
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: 0.05)
                }
            }
            .onChange(of: musicControlWindowEnabled) { _, enabled in
                if enabled {
                    if musicManager.isPlaying || !musicManager.isPlayerIdle {
                        clearMusicControlVisibilityDeadline()
                    }
                    enqueueMusicControlWindowSync(forceRefresh: true)
                } else {
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                    clearMusicControlVisibilityDeadline()
                    hasPendingMusicControlSync = false
                    pendingMusicControlForceRefresh = false
                }
            }
            .onChange(of: coordinator.musicLiveActivityEnabled) { _, enabled in
                if enabled {
                    enqueueMusicControlWindowSync(forceRefresh: true)
                } else {
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                    clearMusicControlVisibilityDeadline()
                    hasPendingMusicControlSync = false
                    pendingMusicControlForceRefresh = false
                }
            }
            .onChange(of: vm.hideOnClosed) { _, hidden in
                if hidden {
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                } else {
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: 0.05)
                }
            }
            .onChange(of: lockScreenManager.isLocked) { _, locked in
                if locked { cancelKeepAwakePeek() }
                if locked {
                    hoverIntentWatch.stop()
                    suppressMusicControlWindowUpdates()
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                } else {
                    releaseMusicControlWindowUpdates(after: musicControlResumeDelay)
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: 0.05)
                }
            }
            .onChange(of: lockScreenManager.shouldDelayPostUnlockMusicHUD) { _, deferred in
                if deferred {
                    suppressMusicControlWindowUpdates()
                    cancelMusicControlWindowSync()
                    hideMusicControlWindow()
                } else {
                    releaseMusicControlWindowUpdates(after: 0)
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: 0.05)
                }
            }
    }

    private func installSecondaryRootLifecycleHandlers<Content: View>(on view: Content) -> some View {
        view
            .onChange(of: showStandardMediaControls) { _, _ in
                handleStandardMediaControlsAvailabilityChange()
            }
            .onChange(of: gestureProgress) { _, _ in
                if shouldShowMusicControlWindow() {
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: 0.05)
                }
            }
            .onChange(of: isHovering) { _, hovering in
                if shouldShowMusicControlWindow() {
                    enqueueMusicControlWindowSync(forceRefresh: true, delay: hovering ? 0.05 : 0.12)
                }
            }
            .onChange(of: recordingManager.isRecording) { _, isRecording in
                if isRecording {
                    stopHoverClickMonitor()
                } else if isHovering && Defaults[.openNotchOnHover] {
                    startHoverClickMonitor()
                }
            }
            .onChange(of: musicManager.isPlaying) { _, isPlaying in
                handleMusicControlPlaybackChange(isPlaying: isPlaying)
            }
            .onChange(of: musicManager.isPlayerIdle) { _, isIdle in
                handleMusicControlIdleChange(isIdle: isIdle)
            }
            .onChange(of: vm.closedNotchSize) { _, _ in
                if shouldShowMusicControlWindow() {
                    enqueueMusicControlWindowSync(forceRefresh: true)
                }
            }
            .onChange(of: vm.effectiveClosedNotchHeight) { _, _ in
                if shouldShowMusicControlWindow() {
                    enqueueMusicControlWindowSync(forceRefresh: true)
                }
            }
            .onAppear {
                if vm.notchState == .closed { menuBarLayout.startTracking() }
            }
            .onChange(of: vm.notchState) { _, state in
                // An open notch covers the menu bar wholesale and is the user's
                // own doing, so there is nothing to step around while it is up.
                if state == .closed {
                    menuBarLayout.startTracking()
                } else {
                    menuBarLayout.stopTracking()
                    // Seen in the open island: no peek is owed, and a held
                    // warning has been read there (F7).
                    cancelKeepAwakePeek()
                    keepAwakeWarningHeld = false
                }
            }
            .onDisappear {
                performViewTeardown()
            }
    }

    /// How far right the closed-notch content has to move so it stops covering
    /// the frontmost app's menus.
    ///
    /// A live activity's left wing draws into the strip of menu bar beside the
    /// notch, which is where the app's own menus live. macOS lays those out
    /// against `NSScreen.auxiliaryTopLeftArea` and there is no way to tell it
    /// some of that strip is spoken for -- both auxiliary areas are read-only.
    /// So the content moves instead of the menus.
    ///
    /// Zero unless something is actually being covered: no live activity, an
    /// open notch, no accessibility permission, or menus that end before the
    /// content begins all leave the notch centred where it belongs.
    private var menuBarClearanceOffset: CGFloat {
        vm.notchState == .closed ? closedMenuBarClearanceOffset : 0
    }

    /// Where the closed island stands beside the menus, worked out while the
    /// island is open too: the card hands back to it there.
    private var closedMenuBarClearanceOffset: CGFloat {
        guard !vm.hideOnClosed,
              !keepAwakeOnIsland,
              restingClosedContentWidth > 0,
              islandHostWidth > 0,
              let measurement = menuBarLayout.measurement,
              let screenFrame = getScreenFrame(currentScreenName)
        else { return 0 }
        // This screen's menu bar, in the top-left coordinates the measurement uses.
        let top = (NSScreen.screens.first?.frame.maxY ?? screenFrame.maxY) - screenFrame.maxY
        return MenuBarLayout.clearanceOffset(
            // The black surface is what covers the menus: the content plus the
            // closed padding on either side, at rest (it no longer grows under
            // the pointer).
            contentWidth: MenuBarLayout.surfaceWidth(
                contentWidth: restingClosedContentWidth,
                padding: activeCornerRadiusInsets.closed.bottom
            ),
            screenFrame: screenFrame,
            measurement: measurement,
            menuBarBand: top...(top + 40),
            hasNotch: !isNonNotchScreen,
            // The window is centred on the screen; content shifted past its
            // edge is clipped to a hard black edge.
            maxRightEdge: screenFrame.midX + islandHostWidth / 2,
            gap: MenuBarLayout.clearanceGap
        )
    }

    /// Whether Keep Awake's surface would touch the frontmost app's menus on
    /// this screen (F1); `nil` while nothing is measured. Its width is the
    /// session's, never the laid-out one: a folded island touches nothing and
    /// would unfold again.
    private var keepAwakeCollides: Bool? {
        guard let measurement = menuBarLayout.measurement,
              let screenFrame = getScreenFrame(currentScreenName)
        else { return nil }
        let top = (NSScreen.screens.first?.frame.maxY ?? screenFrame.maxY) - screenFrame.maxY
        return MenuBarLayout.wingsCollide(
            surfaceWidth: KeepAwakeLiveActivity.surfaceWidth(
                closedNotchWidth: vm.closedNotchSize.width,
                timed: keepAwakeTimed,
                padding: activeCornerRadiusInsets.closed.bottom
            ),
            screenFrame: screenFrame,
            measurement: measurement,
            menuBarBand: top...(top + 40),
            gap: MenuBarLayout.clearanceGap
        )
    }

    /// Keep Awake's wings are out: they fit beside the menus, or a peek or a
    /// held warning shows them anyway. Folded, Keep Awake gives the closed
    /// island to whatever would have it without it (F2).
    private var keepAwakeWingsShown: Bool {
        KeepAwakeFold.wingsShown(
            fit: KeepAwakeFold.wingsFit(
                lastCollides: keepAwakeLastCollides,
                trusted: menuBarLayout.accessibilityTrusted
            ),
            peeking: keepAwakePeeking,
            warningHeld: keepAwakeWarningHeld
        )
    }

    /// Each scan of the front app's menus: folds at the first that finds no
    /// room, unfolds after two in a row that do (`KeepAwakeFold.afterScan`).
    private func applyKeepAwakeScan(_ measurement: MenuBarLayout.Measurement?) {
        guard let measurement, let collides = keepAwakeCollides else { return }
        let noRoom = collides || KeepAwakeFold.menuMayExpand(itemCount: measurement.menuItemFrames.count)
        let next = KeepAwakeFold.afterScan(
            lastCollides: keepAwakeLastCollides,
            evidence: keepAwakeFitEvidence,
            pid: measurement.pid,
            collides: noRoom
        )
        keepAwakeLastCollides = next.lastCollides
        keepAwakeFitEvidence = next.evidence
        // Room found once: check again in 0.2 s rather than wait for a later
        // scan, so the cup comes out promptly and never stays hidden.
        if KeepAwakeFold.wantsConfirmation(keepAwakeOn: keepAwakeActive, collides: noRoom, evidence: next.evidence) {
            menuBarLayout.confirmSoon()
        }
    }

    /// F6: the wings for 2 s after Keep Awake was turned on with the island
    /// closed. One-shot; cancelled by opening, locking and turning it off.
    private func startKeepAwakePeek() {
        keepAwakePeekTask?.cancel()
        keepAwakePeeking = true
        keepAwakePeekTask = Task { @MainActor in
            try? await Task.sleep(for: KeepAwakeFold.peekDuration)
            guard !Task.isCancelled else { return }
            keepAwakePeeking = false
            keepAwakePeekTask = nil
        }
    }

    private func cancelKeepAwakePeek() {
        keepAwakePeekTask?.cancel()
        keepAwakePeekTask = nil
        if keepAwakePeeking { keepAwakePeeking = false }
    }

    /// One line per decision in Debug builds: the app, the answer and what it
    /// was held against, so a live check can be read from the log.
    private func logKeepAwakeDecision(_ reason: String) {
        #if DEBUG
        guard keepAwakeActive else { return }
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?"
        let surface = KeepAwakeLiveActivity.surfaceWidth(
            closedNotchWidth: vm.closedNotchSize.width,
            timed: keepAwakeTimed,
            padding: activeCornerRadiusInsets.closed.bottom
        )
        let midX = getScreenFrame(currentScreenName)?.midX ?? 0
        let menus = menuBarLayout.measurement?.menuItemFrames ?? []
        let leftEnd = menus.filter { $0.midX < midX }.map(\.maxX).max() ?? 0
        let rightStart = menus.filter { $0.midX >= midX }.map(\.minX).min() ?? 0
        let line = "\(reason) app=\(app) collides=\(keepAwakeCollides.map { "\($0)" } ?? "nil")"
            + " last=\(keepAwakeLastCollides.map { "\($0)" } ?? "nil") trusted=\(menuBarLayout.accessibilityTrusted)"
            + " peek=\(keepAwakePeeking) held=\(keepAwakeWarningHeld) shown=\(keepAwakeWingsShown)"
            + String(format: " surface=%.1f...%.1f leftMenuEnd=%.1f rightMenuStart=%.1f",
                     midX - surface / 2, midX + surface / 2, leftEnd, rightStart)
        NSLog("[KeepAwakeFold] %@", line)
        #endif
    }

    @ViewBuilder
      func NotchLayout() -> some View {
          VStack(alignment: .leading) {
              VStack(alignment: .leading) {
                  if isConnectivityHUDVisible {
                      NetworkConnectivityHUD(
                          state: networkConnectivityManager.hudState,
                          closedNotchSize: vm.closedNotchSize,
                          effectiveClosedNotchHeight: vm.effectiveClosedNotchHeight
                      )
                  } else if coordinator.firstLaunch {
                      Spacer()
                      HelloAnimation().frame(width: 200, height: 80).onAppear(perform: {
                          // With a notch the hello the person sees is the card's,
                          // drawn anew there: the 3.5 s start with it.
                          if vm.notchState == .open || neckBandHeight == 0 {
                              vm.closeHello()
                          }
                      })
                      .padding(.top, 40)
                      Spacer()
                  } else {
                        let hasMusicMetadata = !musicManager.songTitle.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty
                            || !musicManager.artistName.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines).isEmpty
                      let hasActiveMusicSnapshot: Bool = {
                          if musicManager.isPlaying { return true }
                          return !musicManager.isPlayerIdle && hasMusicMetadata
                      }()
                      let musicPairingEligible = closedMusicPairingEligible(hasActiveMusicSnapshot: hasActiveMusicSnapshot)
                      let musicSecondary = resolveMusicSecondaryLiveActivity(isMusicPairingEligible: musicPairingEligible)
                      let extensionSecondaryPayloadID = extensionSecondaryPayloadID(for: musicSecondary)
                      let extensionStandalonePayload = resolvedExtensionStandalonePayload(excluding: extensionSecondaryPayloadID)
                      let activeSneakPeekStyle = resolvedSneakPeekStyle()
                      let expansionMatchesSecondary: Bool = {
                          guard let musicSecondary else { return false }
                          switch musicSecondary {
                          case .timer:
                              return currentScreenExpansionType == .timer
                          case .reminder:
                              return currentScreenExpansionType == .reminder
                          case .recording:
                              return currentScreenExpansionType == .recording
                          case .focus:
                              return currentScreenExpansionType == .doNotDisturb
                          case .capsLock:
                              return false
                          case .extensionPayload:
                              return false
                          case .shelf, .clipboardPaused, .keepAwake:
                              return false
                          }
                      }()
                      let canShowMusicDuringExpansion = !isCurrentScreenExpansionVisible
                          || currentScreenExpansionType == .music
                          || expansionMatchesSecondary
                      let isAirPodsListeningModeSneak = coordinator.sneakPeek.type == .bluetoothAudio
                          && coordinator.sneakPeek.value < 0
                          && AirPodsListeningMode.fromHUDSymbol(coordinator.sneakPeek.icon) != nil
                      // Below the system HUDs and Caps Lock, the user's priority list
                      // decides which live indicator gets the closed island.
                      let closedIndicator = ClosedIndicatorResolver.winner(
                          active: activeClosedIndicators(
                              musicActive: canShowMusicDuringExpansion && musicPairingEligible,
                              extensionStandalonePayload: extensionStandalonePayload
                          ),
                          order: closedIndicatorPriority
                      )

                      if currentScreenExpansionType == .battery
                            && isBatteryHUDVisibleOnCurrentScreen
                            && vm.notchState == .closed
                            && Defaults[.showPowerStatusNotifications]
                            && batteryModel.activeTemporaryHUDKind != nil {
                        BatteryTemporaryActivityView(
                            kind: batteryModel.activeTemporaryHUDKind ?? .charging,
                            batteryLevel: displayedBatteryHUDLevel,
                            isLowPowerMode: displayedBatteryHUDUsesLowPowerMode,
                            closedNotchWidth: vm.closedNotchSize.width,
                            baseHeight: vm.effectiveClosedNotchHeight,
                            isDynamicIslandMode: isDynamicIslandMode,
                            topCornerRadius: activeCornerRadiusInsets.closed.top,
                            styleOverride: batteryModel.activeTemporaryHUDKind.map { resolvedBatteryNotificationStyle(for: $0) }
                        )
                        .id(batteryModel.activeTemporaryHUDToken)
                      } else if isSneakPeekVisibleOnCurrentScreen && (Defaults[.inlineHUD] || isAirPodsListeningModeSneak) && (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && (coordinator.sneakPeek.type != .timer) && (coordinator.sneakPeek.type != .reminder) && !coordinator.sneakPeek.type.isExtensionPayload && ((coordinator.sneakPeek.type != .volume && coordinator.sneakPeek.type != .brightness && coordinator.sneakPeek.type != .backlight) || vm.notchState == .closed)
                                // While the island is open its header with the tabs stays
                                // (a Bluetooth or Caps Lock HUD used to replace it).
                                && vm.notchState == .closed {
                          InlineHUD(type: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon, hoverAnimation: .constant(false), gestureProgress: $gestureProgress)
                              .transition(
                                  coordinator.sneakPeek.type == .capsLock
                                      ? AnyTransition.move(edge: .trailing).combined(with: .opacity)
                                      : AnyTransition.opacity
                              )
                      } else if vm.notchState == .closed && capsLockManager.isCapsLockActive && Defaults[.enableCapsLockIndicator] && !vm.hideOnClosed && !lockScreenManager.isLocked {
                          InlineHUD(type: .constant(.capsLock), value: .constant(1.0), icon: .constant(""), hoverAnimation: .constant(false), gestureProgress: $gestureProgress)
                              .transition(AnyTransition.move(edge: .trailing).combined(with: .opacity))
                      } else if let closedIndicator {
                          ClosedIndicatorLiveActivity(
                              closedIndicator,
                              musicSecondary: musicSecondary,
                              extensionStandalonePayload: extensionStandalonePayload
                          )
                      } else if !isCurrentScreenExpansionVisible && vm.notchState == .closed && (!musicManager.isPlaying && musicManager.isPlayerIdle) && IdleAnimationFeature.isAvailable && Defaults[.showNotHumanFace] && !vm.hideOnClosed  {
                          DynamicIslandFaceAnimation().animation(.interactiveSpring, value: musicManager.isPlayerIdle)
                      } else if vm.notchState == .open {
                          DynamicIslandHeader()
                              .frame(height: max(24, vm.effectiveClosedNotchHeight))
                       } else {
                           Rectangle().fill(.clear).frame(width: vm.closedNotchSize.width - 20, height: vm.effectiveClosedNotchHeight)
                       }
                      
                      if isSneakPeekVisibleOnCurrentScreen {
                          if (coordinator.sneakPeek.type != .music) && (coordinator.sneakPeek.type != .battery) && (coordinator.sneakPeek.type != .timer) && (coordinator.sneakPeek.type != .reminder) && (coordinator.sneakPeek.type != .capsLock) && !coordinator.sneakPeek.type.isExtensionPayload && !Defaults[.inlineHUD] && !isAirPodsListeningModeSneak && ((coordinator.sneakPeek.type != .volume && coordinator.sneakPeek.type != .brightness && coordinator.sneakPeek.type != .backlight) || vm.notchState == .closed) {
                              SystemEventIndicatorModifier(eventType: $coordinator.sneakPeek.type, value: $coordinator.sneakPeek.value, icon: $coordinator.sneakPeek.icon, sendEventBack: { _ in
                                  //
                              })
                              .padding(.bottom, 10)
                              .padding(.leading, 4)
                              .padding(.trailing, 8)
                          }
                          // Old sneak peek music
                          else if coordinator.sneakPeek.type == .music {
                              if vm.notchState == .closed && !vm.hideOnClosed && activeSneakPeekStyle == .standard {
                                  HStack(alignment: .center) {
                                      Image(systemName: "music.note")
                                      GeometryReader { geo in
                                          MarqueeText(.constant(musicManager.songTitle + " - " + musicManager.artistName), textColor: .gray, minDuration: 1, frameWidth: geo.size.width)
                                      }
                                  }
                                  .foregroundStyle(.gray)
                                  .padding(.bottom, 10)
                              }
                          }
                          // Timer sneak peek
                          else if coordinator.sneakPeek.type == .timer {
                              if !vm.hideOnClosed && activeSneakPeekStyle == .standard {
                                  HStack(alignment: .center) {
                                      Image(systemName: "timer")
                                      GeometryReader { geo in
                                          MarqueeText(.constant(timerManager.timerName + " - " + timerManager.formattedRemainingTime()), textColor: timerManager.timerColor, minDuration: 1, frameWidth: geo.size.width)
                                      }
                                  }
                                  .foregroundStyle(timerManager.timerColor)
                                  .padding(.bottom, 10)
                              }
                          }
                          else if coordinator.sneakPeek.type == .reminder {
                              if !vm.hideOnClosed && activeSneakPeekStyle == .standard, let reminder = reminderManager.activeReminder {
                                  GeometryReader { geo in
                                      let chipColor = Color(nsColor: reminder.event.calendar.color).ensureMinimumBrightness(factor: 0.7)
                                      HStack(spacing: 6) {
                                          RoundedRectangle(cornerRadius: 2)
                                              .fill(chipColor)
                                              .frame(width: 8, height: 12)
                                          MarqueeText(
                                              .constant(reminderSneakPeekText(for: reminder, now: reminderManager.currentDate)),
                                              textColor: reminderColor(for: reminder, now: reminderManager.currentDate),
                                              minDuration: 1,
                                              frameWidth: max(0, geo.size.width - 14)
                                          )
                                      }
                                  }
                                  .padding(.bottom, 10)
                              }
                          }
                          // Extension live activity sneak peek
                          else if case let .extensionLiveActivity(bundleID, activityID) = coordinator.sneakPeek.type {
                              if !vm.hideOnClosed && activeSneakPeekStyle == .standard {
                                  let payload = extensionLiveActivityManager.payload(bundleIdentifier: bundleID, activityID: activityID)
                                  let descriptor = payload?.descriptor
                                  let accent = (descriptor?.accentColor.swiftUIColor ?? coordinator.sneakPeek.accentColor ?? .gray)
                                      .ensureMinimumBrightness(factor: 0.7)
                                  GeometryReader { geo in
                                      HStack(spacing: 6) {
                                          RoundedRectangle(cornerRadius: 2)
                                              .fill(accent)
                                              .frame(width: 8, height: 12)
                                          MarqueeText(
                                              .constant(
                                                  extensionSneakPeekText(
                                                      preferredTitle: coordinator.sneakPeek.title,
                                                      preferredSubtitle: coordinator.sneakPeek.subtitle,
                                                      descriptor: descriptor
                                                  )
                                              ),
                                              textColor: accent,
                                              minDuration: 1,
                                              frameWidth: max(0, geo.size.width - 14)
                                          )
                                      }
                                  }
                                  .padding(.bottom, 10)
                              }
                          }
                      }
                  }
              }
              .conditionalModifier(shouldFixSizeForSneakPeek()) { view in
                  view
                      .fixedSize()
              }
              .background {
                  GeometryReader { geo in
                      Color.clear
                          .onAppear {
                              closedContentWidth = geo.size.width
                              if !isHovering { restingClosedContentWidth = geo.size.width }
                          }
                          .onChange(of: geo.size.width) { _, width in
                              closedContentWidth = width
                              if !isHovering { restingClosedContentWidth = width }
                          }
                  }
              }
              .pinnedLyrics(isVisible: pinnedLyricsVisible,
                  isContentHidden: isSneakPeekVisibleOnCurrentScreen || isConnectivityHUDVisible)
              // Menu-bar clearance moves the whole surface, not this row
              // (see `configuredMainLayout`).
              .zIndex(2)
              
              ZStack {
                  if vm.notchState == .open {
                      Group {
                          switch coordinator.currentView {
                              case .home:
                                  NotchHomeView(albumArtNamespace: albumArtNamespace)
                              case .shelf:
                                  NotchShelfView()
                              case .timer:
                                  NotchTimerView()
                              case .stats:
                                  NotchStatsView()
                              case .llmUsage:
                                  NotchLLMUsageView()
                            case .notes:
                                NotchNotesView()
                            case .clipboard:
                                BufferTabView()
                            case .screenshots:
                                // Merged into the Clipboard tab; never shown.
                                BufferTabView()
                            case .terminal:
                                NotchTerminalView()
                            case .extensionExperience:
                                if let payload = currentExtensionTabPayload() {
                                    ExtensionNotchExperienceTabView(payload: payload)
                                } else {
                                    NotchHomeView(albumArtNamespace: albumArtNamespace)
                                }
                          }
                      }
                      .id(coordinator.currentView)
                      .transition(tabSwitchTransition)
                  }
              }
              .zIndex(1)
              .allowsHitTesting(vm.notchState == .open)
              .blur(radius: abs(gestureProgress) > 0.3 ? min(abs(gestureProgress), 8) : 0)
              .opacity(abs(gestureProgress) > 0.3 ? min(abs(gestureProgress * 2), 0.8) : 1)
              .animation(.smooth(duration: 0.3), value: coordinator.currentView)
          }
      }

    private func reminderColor(for reminder: ReminderLiveActivityManager.ReminderEntry, now: Date) -> Color {
        if isReminderCritical(reminder, now: now) {
            return .red
        }
        return Color(nsColor: reminder.event.calendar.color).ensureMinimumBrightness(factor: 0.7)
    }

    private func reminderSneakPeekText(for entry: ReminderLiveActivityManager.ReminderEntry, now: Date) -> String {
        let title = entry.event.title.isEmpty ? "Upcoming Reminder" : entry.event.title
        let remaining = max(entry.event.start.timeIntervalSince(now), 0)
        let window = TimeInterval(Defaults[.reminderSneakPeekDuration])

        if window > 0 && remaining <= window {
            return "\(title) • \(String(format: String(localized: "now")))"
        }

        let minutes = Int(ceil(remaining / 60))
        let timeString = reminderTimeFormatter.string(from: entry.event.start)

        if minutes <= 0 {
            return "\(title) • \(String(format: String(localized: "now"))) • \(timeString)"
        } else if minutes == 1 {
            return "\(title) • \(String(format: String(localized: "in %@"), String(localized: "1 min"))) • \(timeString)"
        } else {
            return "\(title) • \(String(format: String(localized: "in %lld"), (minutes))) \(String(format: String(localized: "min plural"))) • \(timeString)"
        }
    }

    private func extensionSneakPeekText(preferredTitle: String, preferredSubtitle: String?, descriptor: AtollLiveActivityDescriptor?) -> String {
        let trimmedPreferredTitle = preferredTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let descriptorTitle = descriptor?.title.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Extension"
        let title = trimmedPreferredTitle.isEmpty ? descriptorTitle : trimmedPreferredTitle

        let trimmedPreferredSubtitle = preferredSubtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let descriptorSubtitle = descriptor?.subtitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let subtitle = !trimmedPreferredSubtitle.isEmpty ? trimmedPreferredSubtitle : descriptorSubtitle

        guard !subtitle.isEmpty else { return title }
        return "\(title) • \(subtitle)"
    }

    private let reminderTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    @ViewBuilder
    func DynamicIslandFaceAnimation() -> some View {
        let sideSize = max(0, vm.effectiveClosedNotchHeight - 12)
        HStack {
            HStack {
                Rectangle()
                    .fill(.clear)
                    .frame(width: sideSize, height: sideSize)
                Rectangle()
                    .fill(.black)
                    .frame(width: vm.closedNotchSize.width - 20)
                IdleAnimationView(isHovering: isHovering)
                    .frame(width: sideSize, height: sideSize)
            }
        }.frame(height: vm.effectiveClosedNotchHeight, alignment: .center)
    }

    @ViewBuilder
    private func MusicLiveActivity(secondary preResolvedSecondary: MusicSecondaryLiveActivity? = nil) -> some View {
        let secondary = preResolvedSecondary ?? resolveMusicSecondaryLiveActivity()
        let closedHeight = vm.effectiveClosedNotchHeight
        // The closed island keeps its size under the pointer: a pointer
        // passing over the notch changes nothing.
        let outerHeight = closedHeight
        let notchContentHeight = max(0, closedHeight - 12)
        let wingBaseWidth = max(0, notchContentHeight + gestureProgress / 2)
        let artworkHeight = max(0, closedHeight - 12)
        let artworkSize = min(artworkHeight, wingBaseWidth)
        let rawCenterBaseWidth = vm.closedNotchSize.width
        let centerBaseWidth = max(rawCenterBaseWidth, 96)
        let inlineSneakPeekActive = (
            coordinator.expandingView.show &&
            (coordinator.expandingView.type == .music || coordinator.expandingView.type == .timer) &&
            Defaults[.enableSneakPeek] &&
            Defaults[.sneakPeekStyles] == .inline
        )
        let resolvedWingWidth = resolvedRightWingWidth(
            for: secondary,
            baseWidth: wingBaseWidth,
            centerBaseWidth: centerBaseWidth,
            notchHeight: notchContentHeight
        )
        let rightWingWidth = closedMusicStyle == .scrollingTitle && musicWingShowsMusic(for: secondary)
            ? max(resolvedWingWidth, scaledWingWidth(baseWidth: wingBaseWidth, centerBaseWidth: centerBaseWidth, factor: 0.6, extra: 40))
            : resolvedWingWidth
        let effectiveCenterWidth = inlineSneakPeekActive ? 380 : centerBaseWidth
        // The island is centred on the camera, so a wider right wing alone
        // would slide the artwork under it: both wings get the same width.
        let leftWingWidth = IslandWings.symmetricWidth(left: wingBaseWidth, right: rightWingWidth)
        let notchWidth = leftWingWidth + effectiveCenterWidth + rightWingWidth
        let badgeBaseSize = max(13, artworkSize * 0.36)
        let badgeDisplaySize = badgeDisplaySize(for: secondary, baseSize: badgeBaseSize)
        let badgeOffset = badgeOverlayOffset(for: secondary, badgeSize: badgeDisplaySize)

        HStack(spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                if closedMusicStyle.showsArtwork {
                    // Keep the matched-geometry source bounded to the closed
                    // artwork square while the surrounding hover flap expands.
                    ZStack(alignment: .bottomTrailing) {
                        Color.clear
                            .frame(width: artworkSize, height: artworkSize)
                            .background(
                                ClosedMusicArt(
                                    art: musicManager.albumArt,
                                    hasArt: closedMusicHasArt,
                                    isPlaying: musicManager.isPlaying,
                                    side: artworkSize
                                )
                            )
                            .clipped()
                            // Into the card the artwork does not fly down from
                            // the wing: the card fades in where it stands.
                            .conditionalModifier(neckBandHeight == 0) { view in
                                view.matchedGeometryEffect(id: "albumArt", in: albumArtNamespace)
                            }
                            .albumArtFlip(angle: musicManager.flipAngle)
                        albumArtBadge(for: secondary, badgeSize: badgeDisplaySize)
                            .offset(x: badgeOffset.width, y: badgeOffset.height)
                            .id(secondary?.id ?? "music-badge")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .frame(width: artworkSize, height: artworkSize, alignment: .bottomTrailing)
                } else {
                    // No artwork in this style: the badge alone, larger, in its place.
                    albumArtBadge(for: secondary, badgeSize: artworkSize * 0.72)
                        .id(secondary?.id ?? "music-badge")
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: artworkSize, height: artworkSize)
                }
            }
            // 8 from the wall, 6 clear of the camera, also while
            // hover or a pull widens the wing. A layout shift, not an offset,
            // so the cover's flight starts where the cover is seen.
            .frame(width: wingBaseWidth, height: notchContentHeight, alignment: .leading)
            .padding(.leading, -ClosedWingE.outset)
            .frame(width: leftWingWidth, alignment: .leading)

            Rectangle()
                .fill(.black)
                .frame(width: effectiveCenterWidth, height: notchContentHeight)
                .overlay(
                    HStack(alignment: .top) {
                        if(coordinator.expandingView.show && coordinator.expandingView.type == .music) {
                            MusicTitleMarqueeView(
                                text: musicManager.songTitle,
                                isExplicit: musicManager.isCurrentTrackExplicit,
                                // Closed text is white; colour lives on the edge only.
                                textColor: DSE.Palette.text,
                                minDuration: 0.4,
                                frameWidth: max(0, (effectiveCenterWidth - vm.closedNotchSize.width) / 2 - 12),
                                badgeHeight: 13
                            )
                            .padding(.leading, 8)
                            .opacity((coordinator.expandingView.show && Defaults[.enableSneakPeek] && Defaults[.sneakPeekStyles] == .inline) ? 1 : 0)
                            Spacer(minLength: vm.closedNotchSize.width)
                            Text(musicManager.artistName)
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(DSE.Palette.textSecondary)
                                .padding(.trailing, 8)
                                .opacity((coordinator.expandingView.show && coordinator.expandingView.type == .music && Defaults[.enableSneakPeek] && Defaults[.sneakPeekStyles] == .inline) ? 1 : 0)
                        } else if(coordinator.expandingView.show && coordinator.expandingView.type == .timer) {
                            MarqueeText(
                                .constant(timerManager.timerName),
                                textColor: timerManager.timerColor,
                                minDuration: 0.4,
                                frameWidth: max(0, (effectiveCenterWidth - vm.closedNotchSize.width) / 2 - 12)
                            )
                            .padding(.leading, 8)
                            .opacity((coordinator.expandingView.show && Defaults[.enableSneakPeek] && Defaults[.sneakPeekStyles] == .inline) ? 1 : 0)
                            Spacer(minLength: vm.closedNotchSize.width)
                            Text(timerManager.formattedRemainingTime())
                                .lineLimit(1)
                                .truncationMode(.tail)
                                .foregroundStyle(timerManager.timerColor)
                                .padding(.trailing, 8)
                                .opacity((coordinator.expandingView.show && coordinator.expandingView.type == .timer && Defaults[.enableSneakPeek] && Defaults[.sneakPeekStyles] == .inline) ? 1 : 0)
                        } else if Defaults[.showSongMetadataInClosedNotch] && isNonNotchScreen && !musicManager.songTitle.isEmpty {
                            MarqueeText(
                                .constant("\(musicManager.songTitle) • \(musicManager.artistName)"),
                                textColor: DSE.Palette.text,
                                minDuration: 3,
                                frameWidth: max(0, effectiveCenterWidth - 16)
                            )
                            .padding(.horizontal, 8)
                        }
                    }
                    .clipped()
                )

            musicRightWing(for: secondary, notchHeight: notchContentHeight, trailingWidth: rightWingWidth)
                .frame(width: rightWingWidth, height: notchContentHeight, alignment: .center)
                .contentShape(Rectangle())
                .onHover { hovering in
                    guard shouldShowClosedMusicWaveformPlayPauseOverlay(for: secondary) else {
                        if isHoveringClosedMusicWaveformControl {
                            isHoveringClosedMusicWaveformControl = false
                        }
                        return
                    }
                    withAnimation(.smooth(duration: 0.16)) {
                        isHoveringClosedMusicWaveformControl = hovering
                    }
                }
                .id(secondary?.id ?? "music-spectrum")
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: notchWidth, height: notchContentHeight)
        .frame(height: outerHeight, alignment: .center)
        // The cover's light on the bottom edge of both wings.
        .background(alignment: .bottom) {
            ClosedMusicLight(
                art: musicManager.albumArt,
                hasArt: closedMusicHasArt,
                isPlaying: musicManager.isPlaying,
                closedNotchWidth: vm.closedNotchSize.width
            )
        }
        .animation(.smooth(duration: 0.25), value: secondary?.id)
    }

    /// False while the player has no cover: the launch stand-in, or the
    /// source's app icon in its place (the open player asks the same).
    private var closedMusicHasArt: Bool {
        musicManager.showsRealArtwork
    }

    private func resolveMusicSecondaryLiveActivity(isMusicPairingEligible: Bool = true) -> MusicSecondaryLiveActivity? {
        // Caps Lock is a system indicator: above the user's list, as on its own.
        if enableCapsLockIndicator && capsLockManager.isCapsLockActive {
            return .capsLock(showLabel: showCapsLockLabel)
        }

        return ClosedIndicatorResolver.firstMusicBadge(order: closedIndicatorPriority) { indicator in
            musicSecondary(for: indicator, isMusicPairingEligible: isMusicPairingEligible)
        }
    }

    /// The badge `indicator` puts next to the music artwork, if it is active.
    private func musicSecondary(for indicator: ClosedIndicator, isMusicPairingEligible: Bool) -> MusicSecondaryLiveActivity? {
        switch indicator {
        case .clipboardPaused:
            return clipboardHistoryPaused && !lockScreenManager.isLocked ? .clipboardPaused : nil
        case .timer:
            return coordinator.timerLiveActivityEnabled && timerManager.isTimerActive ? .timer : nil
        case .reminder:
            guard enableReminderLiveActivity, reminderManager.isActive, let reminder = reminderManager.activeReminder else { return nil }
            return .reminder(reminder)
        case .recording:
            return enableScreenRecordingDetection && showRecordingIndicator && recordingManager.isRecording ? .recording : nil
        case .focus:
            guard enableDoNotDisturbDetection && showDoNotDisturbIndicator && doNotDisturbManager.isDoNotDisturbActive else { return nil }
            return .focus(FocusModeType.resolve(identifier: doNotDisturbManager.currentFocusModeIdentifier, name: doNotDisturbManager.currentFocusModeName))
        case .extensionActivity:
            guard isMusicPairingEligible, let extensionPayload = resolvedExtensionMusicPayload() else { return nil }
            return .extensionPayload(extensionPayload)
        case .shelf:
            // "+N" for a moment after files were added, not the whole time.
            guard let flash = shelfFlash.flash, !lockScreenManager.isLocked else { return nil }
            return .shelf(count: flash.added)
        case .keepAwake:
            return enableCaffeinate && keepAwakeActive && !lockScreenManager.isLocked ? .keepAwake : nil
        case .screenshot, .colorPicked, .music, .download, .localSend, .privacy:
            return nil
        }
    }

    /// Indicators that could take the closed island right now, before the
    /// priority list picks one. Each keeps upstream's own conditions.
    private func activeClosedIndicators(musicActive: Bool, extensionStandalonePayload: ExtensionLiveActivityPayload?) -> Set<ClosedIndicator> {
        let shown = vm.notchState == .closed && !vm.hideOnClosed
        let locked = lockScreenManager.isLocked
        func expansionAllows(_ type: SneakContentType) -> Bool {
            !isCurrentScreenExpansionVisible || currentScreenExpansionType == type
        }

        var active = Set<ClosedIndicator>()
        if shown && !locked && screenshotManager.flash != nil { active.insert(.screenshot) }
        if shown && !locked && colorFlash.color != nil { active.insert(.colorPicked) }
        if musicActive { active.insert(.music) }
        if shown && !locked && !coordinator.expandingView.show && clipboardHistoryPaused { active.insert(.clipboardPaused) }
        if shown && expansionAllows(.timer) && timerManager.isTimerActive && coordinator.timerLiveActivityEnabled { active.insert(.timer) }
        if shown && expansionAllows(.reminder) && reminderManager.isActive && enableReminderLiveActivity { active.insert(.reminder) }
        if shown && expansionAllows(.recording) && recordingManager.isRecording
            && Defaults[.enableScreenRecordingDetection] && Defaults[.showRecordingIndicator] { active.insert(.recording) }
        if shown && expansionAllows(.download) && downloadManager.isDownloading && Defaults[.enableDownloadListener] { active.insert(.download) }
        if shown && !isCurrentScreenExpansionVisible && localSendLiveActivityActive { active.insert(.localSend) }
        if shown && !locked && expansionAllows(.doNotDisturb)
            && Defaults[.enableDoNotDisturbDetection] && Defaults[.showDoNotDisturbIndicator]
            && (doNotDisturbManager.isDoNotDisturbActive || doNotDisturbManager.isFocusToastDismissing) { active.insert(.focus) }
        if shown && expansionAllows(.privacy) && privacyManager.hasAnyIndicator
            && (Defaults[.enableCameraDetection] || Defaults[.enableMicrophoneDetection]) { active.insert(.privacy) }
        if extensionStandalonePayload != nil { active.insert(.extensionActivity) }
        if shown && !locked && !coordinator.expandingView.show && shelfFlash.flash != nil { active.insert(.shelf) }
        if shown && !locked && !coordinator.expandingView.show && enableCaffeinate && keepAwakeActive && keepAwakeWingsShown { active.insert(.keepAwake) }
        return active
    }

    /// The live indicator that won the closed island.
    @ViewBuilder
    private func ClosedIndicatorLiveActivity(
        _ indicator: ClosedIndicator,
        musicSecondary: MusicSecondaryLiveActivity?,
        extensionStandalonePayload: ExtensionLiveActivityPayload?
    ) -> some View {
        switch indicator {
        case .screenshot:
            if let flash = screenshotManager.flash {
                // New screenshot: thumbnail and batch count for a moment.
                ClosedScreenshotFlash(flash: flash)
                    .transition(.opacity.animation(.smooth(duration: 0.25)))
            }
        case .colorPicked:
            if let color = colorFlash.color {
                // A pick: swatch and hex for a moment; the colour is copied.
                ColorPickedLiveActivity(color: color)
                    .transition(.opacity.animation(.smooth(duration: 0.25)))
            }
        case .music:
            MusicLiveActivity(secondary: musicSecondary)
                .id("closed-music-live-activity")
                .transition(closedLiveActivitySwapTransition)
        case .clipboardPaused:
            ClipboardPausedLiveActivity()
                .transition(.opacity.animation(.smooth(duration: 0.25)))
        case .timer:
            TimerLiveActivity()
        case .reminder:
            ReminderLiveActivity()
        case .recording:
            RecordingLiveActivity(hoverAnimation: $isHovering, gestureProgress: $gestureProgress)
        case .download:
            DownloadLiveActivity()
                .transition(.blurReplace.animation(.interactiveSpring(dampingFraction: 1.2)))
        case .localSend:
            LocalSendLiveActivity()
                .transition(.blurReplace.animation(.interactiveSpring(dampingFraction: 1.2)))
        case .focus:
            DoNotDisturbLiveActivity()
        case .privacy:
            PrivacyLiveActivity()
        case .extensionActivity:
            if let extensionPayload = extensionStandalonePayload {
                ExtensionLiveActivityStandaloneView(
                    payload: extensionPayload,
                    layout: extensionStandaloneLayout(
                        for: extensionPayload,
                        notchHeight: vm.effectiveClosedNotchHeight
                    ),
                    isHovering: isHovering
                )
            }
        case .shelf:
            ShelfInlineLiveActivity()
                .transition(.opacity.animation(.smooth(duration: 0.25)))
        case .keepAwake:
            KeepAwakeLiveActivity()
                // Out: the glyphs go in 120 ms while the wings fold. In: they
                // come 60 ms after the wings start to grow (M1, M2).
                .transition(reduceMotion
                    ? .opacity.animation(.easeOut(duration: 0.15))
                    : .asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.15).delay(0.06)),
                        removal: .opacity.animation(.easeOut(duration: 0.12))
                    ))
                .onAppear { keepAwakeOnIsland = true }
                .onDisappear {
                    keepAwakeOnIsland = false
                    // Whatever took the island (a HUD, music, the lock) has
                    // also taken the peek: it does not come back over the menus.
                    cancelKeepAwakePeek()
                }
        }
    }

    private func resolvedRightWingWidth(for secondary: MusicSecondaryLiveActivity?, baseWidth: CGFloat, centerBaseWidth: CGFloat, notchHeight: CGFloat) -> CGFloat {
        guard let secondary else { return baseWidth }

        switch secondary {
        case .timer:
            return timerRightWingWidth(baseWidth: baseWidth, centerBaseWidth: centerBaseWidth)
        case .reminder(let entry):
            return reminderRightWingWidth(for: entry, baseWidth: baseWidth, notchHeight: notchHeight, now: reminderManager.currentDate)
        case .capsLock(let showLabel):
            return showLabel ? scaledWingWidth(baseWidth: baseWidth, centerBaseWidth: centerBaseWidth, factor: 0.4, extra: 12) : baseWidth
        case .focus:
            return focusRightWingWidth(baseWidth: baseWidth)
        case .recording:
            return recordingRightWingWidth(baseWidth: baseWidth)
        case .extensionPayload(let payload):
            let maxWidth = baseWidth + centerBaseWidth * 0.6
            return ExtensionLayoutMetrics.trailingWidth(for: payload, baseWidth: baseWidth, maxWidth: maxWidth)
        case .shelf, .clipboardPaused, .keepAwake:
            return baseWidth
        }
    }

    private func timerRightWingWidth(baseWidth: CGFloat, centerBaseWidth: CGFloat) -> CGFloat {
        if timerShowsCountdown {
            return timerCountdownWingWidth(baseWidth: baseWidth)
        }

        let showsProgress = timerShowsProgress
        let usesRingProgress = timerProgressStyle == .ring

        switch (showsProgress, usesRingProgress) {
        case (true, true):
            return scaledWingWidth(baseWidth: baseWidth, centerBaseWidth: centerBaseWidth, factor: 0.46, extra: 18)
        case (true, false):
            return scaledWingWidth(baseWidth: baseWidth, centerBaseWidth: centerBaseWidth, factor: 0.52, extra: 24)
        case (false, _):
            return scaledWingWidth(baseWidth: baseWidth, centerBaseWidth: centerBaseWidth, factor: 0.38, extra: 12)
        }
    }

    private func timerCountdownWingWidth(baseWidth: CGFloat) -> CGFloat {
        let padding: CGFloat = 18
        let ringWidth: CGFloat = (timerShowsProgress && timerProgressStyle == .ring) ? 30 : 0
        let spacing: CGFloat = (ringWidth > 0) ? 8 : 0
        let countdownText = timerManager.formattedRemainingTime()
        let countdownWidth = TimerSupplementMetrics.countdownFrameWidth(for: countdownText)
        return max(baseWidth, padding + ringWidth + spacing + countdownWidth)
    }

    private func reminderRightWingWidth(for entry: ReminderLiveActivityManager.ReminderEntry, baseWidth: CGFloat, notchHeight: CGFloat, now: Date) -> CGFloat {
        let padding: CGFloat = 16
        switch reminderPresentationStyle {
        case .ringCountdown:
            let diameter = ReminderSupplementMetrics.ringDiameter(for: notchHeight)
            return max(baseWidth, padding + diameter)
        case .digital:
            let countdownText = ReminderSupplementMetrics.digitalCountdownText(for: entry, now: now)
            let width = ReminderSupplementMetrics.digitalFrameWidth(for: countdownText)
            return max(baseWidth, padding + width)
        case .minutes:
            let minutesText = ReminderSupplementMetrics.minutesCountdownText(for: entry, now: now)
            let width = ReminderSupplementMetrics.minutesFrameWidth(for: minutesText)
            return max(baseWidth, padding + width)
        }
    }

    private func focusRightWingWidth(baseWidth: CGFloat) -> CGFloat {
        // Focus pairings now mirror the default music spectrum width to keep the notch compact.
        return baseWidth
    }

    private func recordingRightWingWidth(baseWidth: CGFloat) -> CGFloat {
        // Keep recording pairings compact by reducing the width relative to the notch height.
        let absoluteMin: CGFloat = 38
        let preferredWidth = max(baseWidth * 0.6, 0)
        let maxWidth = min(baseWidth - 6, 52)
        let clampedPreferred = min(preferredWidth, maxWidth)
        return min(baseWidth, max(absoluteMin, clampedPreferred))
    }

    private func scaledWingWidth(baseWidth: CGFloat, centerBaseWidth: CGFloat, factor: CGFloat, extra: CGFloat) -> CGFloat {
        max(baseWidth, max(centerBaseWidth * factor, baseWidth + extra))
    }

    @ViewBuilder
    private func albumArtBadge(for secondary: MusicSecondaryLiveActivity?, badgeSize: CGFloat) -> some View {
        if let secondary, badgeSize > 0 {
            ZStack {
                Circle()
                    .fill(Color.black)

                switch secondary {
                case .timer:
                    Image(systemName: "timer")
                        .font(.system(size: badgeSize * 0.55, weight: .semibold))
                        .foregroundStyle(timerAccentColor)
                case .reminder(let entry):
                    let accent = reminderColor(for: entry, now: reminderManager.currentDate)
                    Image(systemName: "clock")
                        .font(.system(size: badgeSize * 0.55, weight: .semibold))
                        .foregroundStyle(accent)
                case .focus(let mode):
                    mode.resolvedActiveIcon(usePrivateSymbol: true)
                        .renderingMode(.template)
                        .font(.system(size: badgeSize * 0.5, weight: .semibold))
                        .foregroundStyle(mode.accentColor)
                case .recording:
                    Circle()
                        .fill(Color.red)
                        .frame(width: badgeSize * 0.45, height: badgeSize * 0.45)
                        .modifier(PulsingModifier())
                case .capsLock:
                    Image(systemName: "capslock.fill")
                        .font(.system(size: badgeSize * 0.5, weight: .semibold))
                        .foregroundStyle(capsLockTintMode.color)
                case .extensionPayload(let payload):
                    ExtensionBadgeIconView(
                        descriptor: payload.descriptor.leadingIcon,
                        accent: payload.descriptor.accentColor.swiftUIColor,
                        size: badgeSize
                    )
                case .shelf:
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: badgeSize * 0.50, weight: .semibold))
                        .foregroundStyle(.white)
                case .clipboardPaused:
                    Image(systemName: "pause.fill")
                        .font(.system(size: badgeSize * 0.45, weight: .bold))
                        .foregroundStyle(.orange)
                case .keepAwake:
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: badgeSize * 0.45, weight: .semibold))
                        .foregroundStyle(DS.Palette.attention)
                }
            }
            .frame(width: badgeSize, height: badgeSize)
            .shadow(color: .black.opacity(0.35), radius: 3, x: 0, y: 1)
            .transition(.opacity.combined(with: .scale))
        } else {
            EmptyView()
        }
    }

    private func badgeDisplaySize(for secondary: MusicSecondaryLiveActivity?, baseSize: CGFloat) -> CGFloat {
        guard let secondary else { return baseSize }
        switch secondary {
        default:
            return baseSize
        }
    }

    private func badgeOverlayOffset(for secondary: MusicSecondaryLiveActivity?, badgeSize: CGFloat) -> CGSize {
        guard let secondary else { return CGSize(width: badgeSize * 0.2, height: badgeSize * 0.25) }
        switch secondary {
        default:
            return CGSize(width: badgeSize * 0.2, height: badgeSize * 0.25)
        }
    }

    @ViewBuilder
    private func musicRightWing(for secondary: MusicSecondaryLiveActivity?, notchHeight: CGFloat, trailingWidth: CGFloat) -> some View {
        switch secondary {
        case .timer:
            MusicTimerSupplementView(
                timerManager: timerManager,
                accentColor: timerAccentColor,
                showsCountdown: timerShowsCountdown,
                showsProgress: timerShowsProgress,
                progressStyle: timerProgressStyle,
                notchHeight: notchHeight
            )
        case .reminder(let entry):
            MusicReminderSupplementView(
                entry: entry,
                now: reminderManager.currentDate,
                style: reminderPresentationStyle,
                accent: reminderColor(for: entry, now: reminderManager.currentDate),
                notchHeight: notchHeight
            )
        case .capsLock(let showLabel):
            if showLabel {
                MusicCapsLockLabelView(color: capsLockTintMode.color)
            } else {
                closedMusicWing(forceSpectrum: true, trailingWidth: trailingWidth)
            }
        case .focus:
            closedMusicWing(forceSpectrum: true, trailingWidth: trailingWidth)
        case .recording:
            closedMusicWing(forceSpectrum: true, trailingInset: 6, trailingWidth: trailingWidth)
        case .extensionPayload(let payload):
            ExtensionMusicWingView(payload: payload, notchHeight: notchHeight, trailingWidth: trailingWidth)
        case .shelf(let count):
            // Files just added: "+N" for a moment.
            Text("+\(count)")
                .font(.system(.callout, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.numericText(countsDown: false))
                .animation(.smooth(duration: 0.3), value: count)
                .frame(alignment: .center)
        case .clipboardPaused, .keepAwake, .none:
            closedMusicWing(
                forceSpectrum: false,
                enableClosedPlayPauseOverlay: shouldShowClosedMusicWaveformPlayPauseOverlay(for: secondary),
                trailingWidth: trailingWidth
            )
        }
    }

    /// Whether the right wing shows music itself (and not the badge's own view).
    private func musicWingShowsMusic(for secondary: MusicSecondaryLiveActivity?) -> Bool {
        switch secondary {
        case .none, .clipboardPaused, .focus, .recording, .keepAwake:
            return true
        case .capsLock(let showLabel):
            return !showLabel
        case .timer, .reminder, .extensionPayload, .shelf:
            return false
        }
    }

    /// The music part of the right wing in the chosen closed-music style.
    @ViewBuilder
    private func closedMusicWing(
        forceSpectrum: Bool,
        trailingInset: CGFloat = 0,
        enableClosedPlayPauseOverlay: Bool = false,
        trailingWidth: CGFloat
    ) -> some View {
        switch closedMusicStyle {
        case .artworkAndVisualizer, .visualizerOnly:
            spectrumView(
                forceSpectrum: forceSpectrum,
                trailingInset: trailingInset,
                enableClosedPlayPauseOverlay: enableClosedPlayPauseOverlay
            )
        case .scrollingTitle:
            MarqueeText(
                .constant(closedMusicTitleText),
                font: .callout,
                nsFont: .callout,
                // Closed text is white; colour lives only on the edge.
                textColor: DSE.Palette.text,
                minDuration: 3,
                frameWidth: max(0, trailingWidth - 12 - trailingInset)
            )
            .padding(.trailing, 6 + trailingInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .artworkOnly, .nothing:
            Color.clear
        }
    }

    private var closedMusicTitleText: String {
        let artist = musicManager.artistName.trimmingCharacters(in: .whitespacesAndNewlines)
        return artist.isEmpty ? musicManager.songTitle : "\(musicManager.songTitle) — \(artist)"
    }

    @ViewBuilder
    private func SpectrumVisualizer(
        useMusicVisualizer: Bool,
        forceSpectrum: Bool
    ) -> some View {
        let width = CGFloat(Defaults[.visualizerBarCount]) * 4
        if useMusicVisualizer || forceSpectrum {
            if Defaults[.enableRealTimeWaveform] {
                // The live wave the user turned on (it needs the audio tap),
                // white like the static wave: colour lives only on the edge.
                Rectangle()
                    .fill(DSE.Palette.text)
                    // As wide as the bars, like the lock screen and extension
                    // visualizers; a fixed 50 pt ran past the closed wing.
                    .frame(width: width)
                    .mask {
                        RealTimeAudioSpectrumView(isPlaying: $musicManager.isPlaying)
                            .frame(width: width, height: 12)
                    }
            } else {
                // The static white wave; nothing ticks while it shows.
                ClosedMusicWave(isPlaying: musicManager.isPlaying)
            }
        }
    }

    @ViewBuilder
    private func spectrumView(
        forceSpectrum: Bool,
        trailingInset: CGFloat = 0,
        enableClosedPlayPauseOverlay: Bool = false
    ) -> some View {
        if useMusicVisualizer || forceSpectrum {
            // Under the pointer the glyph takes the wave's place; no plate, no blur.
            let showsGlyph = enableClosedPlayPauseOverlay && isHoveringClosedMusicWaveformControl
            SpectrumVisualizer(useMusicVisualizer: useMusicVisualizer, forceSpectrum: forceSpectrum)
                .opacity(showsGlyph ? 0 : 1)
                .overlay {
                    if enableClosedPlayPauseOverlay {
                        Image(systemName: musicManager.isPlaying ? "pause.fill" : "play.fill")
                            .font(DSE.Typeface.glyphClosed)
                            .foregroundStyle(DSE.Palette.text)
                            .opacity(showsGlyph ? 1 : 0)
                            .contentTransition(.symbolEffect(.replace))
                            .allowsHitTesting(false)
                    }
                }
                // Flush right, 8 from the wall.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(.trailing, trailingInset)
                .offset(x: ClosedWingE.outset)
                .animation(.smooth(duration: 0.16), value: isHoveringClosedMusicWaveformControl)
                .animation(.smooth(duration: 0.2), value: musicManager.isPlaying)
        } else {
            LottieAnimationView(isPlaying: musicManager.isPlaying)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var timerAccentColor: Color {
        switch timerIconColorMode {
        case .adaptive:
            if let presetId = timerManager.activePresetId,
               let preset = timerPresets.first(where: { $0.id == presetId }) {
                return preset.color
            }
            return timerManager.timerColor
        case .solid:
            return timerSolidColor
        }
    }

    private func reminderIconName(for reminder: ReminderLiveActivityManager.ReminderEntry, now: Date) -> String {
        isReminderCritical(reminder, now: now) ? ReminderLiveActivityManager.criticalIconName : ReminderLiveActivityManager.standardIconName
    }

    private func isReminderCritical(_ reminder: ReminderLiveActivityManager.ReminderEntry, now: Date) -> Bool {
        let window = TimeInterval(Defaults[.reminderSneakPeekDuration])
        guard window > 0 else { return false }
        let remaining = reminder.event.start.timeIntervalSince(now)
        return remaining > 0 && remaining <= window
    }

    private func extensionSecondaryPayloadID(for secondary: MusicSecondaryLiveActivity?) -> String? {
        guard case let .extensionPayload(payload) = secondary else { return nil }
        return payload.id
    }

    private func resolvedExtensionMusicPayload() -> ExtensionLiveActivityPayload? {
        let candidates = extensionLiveActivityManager.sortedActivities(for: true)
        guard let payload = candidates.first else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "no eligible coexistence payloads",
                pendingCount: candidates.count
            )
            ExtensionRoutingDiagnostics.shared.reset(.music)
            return nil
        }

        guard enableExtensionLiveActivities else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "feature toggle disabled",
                pendingCount: candidates.count
            )
            return nil
        }

        guard closedMusicContentEnabled else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "music content disabled",
                pendingCount: candidates.count
            )
            return nil
        }

        guard vm.notchState == .closed else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "notch is \(vm.notchState)",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !vm.hideOnClosed else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "hideOnClosed engaged (fullscreen)",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !lockScreenManager.isLocked else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "lock screen currently active",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !isMusicHUDDeferredAfterUnlock else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "waiting for lock screen unlock animation to finish",
                pendingCount: candidates.count
            )
            return nil
        }

        guard coordinator.musicLiveActivityEnabled else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .music,
                reason: "music live activity disabled in settings",
                pendingCount: candidates.count
            )
            return nil
        }

        ExtensionRoutingDiagnostics.shared.logDisplay(.music, payload: payload)
        return payload
    }

    private func resolvedExtensionStandalonePayload(excluding musicPayloadID: String?) -> ExtensionLiveActivityPayload? {
        let baseCandidates = extensionLiveActivityManager.sortedActivities()
        guard !baseCandidates.isEmpty else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "no active extension payloads",
                pendingCount: 0
            )
            ExtensionRoutingDiagnostics.shared.reset(.standalone)
            return nil
        }

        let candidates = baseCandidates.filter { $0.id != musicPayloadID }
        guard let payload = candidates.first else {
            if let musicPayloadID {
                ExtensionRoutingDiagnostics.shared.logSuppression(
                    .standalone,
                    reason: "all pending payloads are paired with music (\(musicPayloadID))",
                    pendingCount: baseCandidates.count
                )
            } else {
                ExtensionRoutingDiagnostics.shared.logSuppression(
                    .standalone,
                    reason: "no standalone payloads after filtering",
                    pendingCount: baseCandidates.count
                )
                ExtensionRoutingDiagnostics.shared.reset(.standalone)
            }
            return nil
        }

        guard enableExtensionLiveActivities else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "feature toggle disabled",
                pendingCount: candidates.count
            )
            return nil
        }

        guard vm.notchState == .closed else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "notch is \(vm.notchState)",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !vm.hideOnClosed else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "hideOnClosed engaged (fullscreen)",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !lockScreenManager.isLocked else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "lock screen currently active",
                pendingCount: candidates.count
            )
            return nil
        }

        guard vm.effectiveClosedNotchHeight > 0 else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "effective notch height is \(vm.effectiveClosedNotchHeight)",
                pendingCount: candidates.count
            )
            return nil
        }

        guard !isCurrentScreenExpansionVisible else {
            ExtensionRoutingDiagnostics.shared.logSuppression(
                .standalone,
                reason: "expanding view \(String(describing: currentScreenExpansionType ?? coordinator.expandingView.type)) visible",
                pendingCount: candidates.count
            )
            return nil
        }

        ExtensionRoutingDiagnostics.shared.logDisplay(.standalone, payload: payload)
        return payload
    }

    /// At rest only: the closed island keeps its size under the pointer.
    private func extensionStandaloneLayout(for payload: ExtensionLiveActivityPayload, notchHeight: CGFloat) -> ExtensionStandaloneLayout {
        let outerHeight = notchHeight
        let contentHeight = max(0, notchHeight - 12)
        let leadingWidth = max(contentHeight, 44)
        let centerWidth: CGFloat = max(vm.closedNotchSize.width, 96)
        let trailingWidth = ExtensionLayoutMetrics.trailingWidth(
            for: payload,
            baseWidth: leadingWidth,
            maxWidth: leadingWidth + centerWidth * 0.6
        )
        return ExtensionStandaloneLayout.equalWings(
            outerHeight: outerHeight,
            contentHeight: contentHeight,
            leadingContentWidth: leadingWidth,
            centerWidth: centerWidth,
            trailingContentWidth: trailingWidth
        )
    }

    @MainActor
    private final class ExtensionRoutingDiagnostics {
        static let shared = ExtensionRoutingDiagnostics()

        enum Channel: Hashable {
            case music
            case standalone

            var label: String {
                switch self {
                case .music:
                    return "music pairing"
                case .standalone:
                    return "standalone notch"
                }
            }
        }

        private var lastMessages: [Channel: String] = [:]

        func logSuppression(_ channel: Channel, reason: String, pendingCount: Int) {
            log("Extension \(channel.label) suppressed: \(reason) (pending: \(pendingCount))", channel: channel)
        }

        func logDisplay(_ channel: Channel, payload: ExtensionLiveActivityPayload) {
            log("Extension \(channel.label) showing \(payload.descriptor.id) from \(payload.bundleIdentifier)", channel: channel)
        }

        func reset(_ channel: Channel) {
            lastMessages.removeValue(forKey: channel)
        }

        private func log(_ message: String, channel: Channel) {
            guard Defaults[.extensionDiagnosticsLoggingEnabled] else { return }
            guard lastMessages[channel] != message else { return }
            lastMessages[channel] = message
            Logger.log(message, category: .extensions)
        }
    }
    
    @ViewBuilder
    var dragDetector: some View {
        if lockScreenManager.isLocked {
            EmptyView()
        } else if Defaults[.dynamicShelf] {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                // A drag out of the island let go over the island again is
                // not a drop: refusing it keeps "remove after drag" from
                // counting it and the drag animates back.
                .onDrop(of: [.data], isTargeted: $vm.dragDetectorTargeting) { _ in
                    !(ScreenshotShelfManager.shared.isDragging
                        || ShelfSelectionModel.shared.isDragging
                        || ClipboardManager.shared.isDraggingItem)
                }
                .onChange(of: vm.anyDropZoneTargeting) { _, isTargeted in
                    if isTargeted {
                        dragLeaveWork?.cancel()
                        dragLeaveWork = nil
                        let draggingOut = ScreenshotShelfManager.shared.isDragging
                            || ShelfSelectionModel.shared.isDragging
                            || ClipboardManager.shared.isDraggingItem
                        if NotchTabLayout.shouldOpenShelfOnFileDrag(
                            enabled: Defaults[.openShelfOnFileDrag],
                            shelfVisible: NotchTabLayout.isVisible(.shelf),
                            notchClosed: vm.notchState == .closed,
                            draggingOutOfIsland: draggingOut
                        ) {
                            coordinator.currentView = .shelf
                        }
                        if vm.notchState == .closed, !draggingOut {
                            openNotch()
                        }
                    } else if !isTargeted {
                        if vm.dropEvent {
                            vm.dropEvent = false
                            // The drag opened the island with no hover, so
                            // nothing would close it once the pointer goes.
                            recheckHoverAfterHold()
                            return
                        }

                        vm.dropEvent = false
                        scheduleDragLeaveCheck()
                    }
                }
        } else {
            EmptyView()
        }
    }

    /// A drag that left only for a moment, as the island grew under it, is back
    /// before this runs. See DragLeavePolicy.
    private func scheduleDragLeaveCheck() {
        dragLeaveWork?.cancel()
        let work = DispatchWorkItem {
            switch DragLeavePolicy.decide(
                targeted: vm.anyDropZoneTargeting,
                buttonHeld: NSEvent.pressedMouseButtons & 1 != 0,
                pointerInsideWindow: isPointInsideNotchWindow(),
                holdOpen: shouldPreventAutoClose()
            ) {
            case .keepOpen:
                dragLeaveWork = nil
            case .wait:
                scheduleDragLeaveCheck()
            case .recheckHover:
                dragLeaveWork = nil
                vm.shouldRecheckHover.toggle()
            case .close:
                dragLeaveWork = nil
                if vm.notchState == .open { vm.close() }
            }
        }
        dragLeaveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + DragLeavePolicy.grace, execute: work)
    }

    /// After a popover closes, a drag out ends or a file is dropped. Where the
    /// pointer is now decides: hover events did not arrive meanwhile, so
    /// `isHovering` may still say what it said before.
    private func recheckHoverAfterHold() {
        runAfter(0.1) {
            switch OpenCardHover.afterRecheck(
                notchOpen: vm.notchState == .open,
                held: shouldPreventAutoClose(),
                pointerInsideWindow: isPointInsideNotchWindow()
            ) {
            case .nothing:
                break
            case .keepOpen:
                // A pointer at rest sends no hover event: without this the
                // poll would take it for gone and close the card under it.
                // Outside the window the flag holds nothing (`OpenCardHover`).
                if showsOpenCard, isPointerOnOpenCardZone() {
                    pointerOverIslandView = true
                    hoverFlagAssumed = true
                }
                if !isHovering {
                    isHovering = true
                    startHiddenEdgeHoverPolling()
                }
            case .close:
                isHovering = false
                vm.close()
            }
        }
    }

    /// The pointer on the card itself, not on the clear margin of the
    /// island's window around it (`OpenCardHover.cardZone`).
    private func isPointerOnOpenCardZone(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard let appDelegate = AppDelegate.shared else { return false }
        let windows: [NSWindow] = Defaults[.showOnAllDisplays]
            ? Array(appDelegate.windows.values)
            : [appDelegate.window].compactMap { $0 }
        return windows.contains { window in
            IslandHoverZone.contains(
                OpenCardHover.cardZone(
                    windowFrame: window.frame,
                    sideInset: openCardSideInset,
                    bottomPadding: notchBottomPadding
                ),
                location
            )
        }
    }

    // MARK: - Private Methods
    private func openNotch() {
        if vm.notchState == .closed {
            openBandFootprint = closedIslandFootprintUnderPointer()
        }
        vm.open()
    }

    /// The closed island's hit area as it is drawn now, wings included, when
    /// the pointer is on it and the open island will leave the menu bar
    /// beside its neck (`openBandFootprint`). Read while still closed, so it
    /// keeps the menu-clearance shift (0 once open) on the side it was drawn.
    private func closedIslandFootprintUnderPointer(_ location: NSPoint = NSEvent.mouseLocation) -> CGRect? {
        guard neckBandHeight > 0,
              let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName })
        else { return nil }
        let footprint = closedNotchHitArea(
            on: screen,
            surfaceWidth: MenuBarLayout.surfaceWidth(
                contentWidth: closedContentWidth,
                padding: notchHorizontalPadding
            )
        )
        return IslandHoverZone.contains(footprint, location) ? footprint : nil
    }

    /// Drops `openBandFootprint` once the pointer has left it or gone down
    /// into the panel (below the menu bar): from then on only the neck is
    /// the island in the menu bar, so it never stays open over the titles.
    private func releaseOpenBandFootprintIfLeft(_ location: NSPoint = NSEvent.mouseLocation) {
        guard let footprint = openBandFootprint else { return }
        let stillOnIt = vm.notchState == .open
            && IslandHoverZone.contains(footprint, location)
            && NSScreen.screens.first(where: { $0.localizedName == currentScreenName })
                .map { location.y >= $0.frame.maxY - neckBandHeight } == true
        if !stillOnIt {
            openBandFootprint = nil
        }
    }

    /// Open, whether the pointer still rests on the closed island it opened
    /// from, in the menu bar beside the neck (`openBandFootprint`).
    private func isPointerOverOpenBandFootprint(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        releaseOpenBandFootprintIfLeft(location)
        return openBandFootprint != nil
    }

    private func shouldShowClosedMusicWaveformPlayPauseOverlay(for secondary: MusicSecondaryLiveActivity?) -> Bool {
        guard secondary == nil, closedMusicStyle.showsVisualizer else { return false }
        return isClosedMusicGestureContext && !Defaults[.openNotchOnHover]
    }

    private var isClosedMusicGestureContext: Bool {
        vm.notchState == .closed
            && coordinator.musicLiveActivityEnabled
            && closedMusicContentEnabled
            && !vm.hideOnClosed
            && !lockScreenManager.isLocked
            && !isMusicHUDDeferredAfterUnlock
            && !isCurrentScreenExpansionVisible
            && (!musicManager.isPlayerIdle || musicManager.bundleIdentifier != nil)
            && !coordinator.firstLaunch
    }

    private func handleClosedMusicWaveformTapIfNeeded() -> Bool {
        guard shouldShowClosedMusicWaveformPlayPauseOverlay(for: nil),
              isHoveringClosedMusicWaveformControl else {
            return false
        }

        if Defaults[.enableHaptics] {
            triggerHapticIfAllowed()
        }
        musicManager.playPause()
        return true
    }

    private func hiddenHoverActivationContainsMouse(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName }) else {
            return false
        }

        let horizontalPadding: CGFloat = 8
        let activationWidth = vm.closedNotchSize.width + horizontalPadding * 2
        let activationHeight = max(vm.closedNotchSize.height + zeroHeightHoverPadding, 14)

        // Follows the rendered content: when a live activity has stepped aside
         // from the menus, activating at the old centre would arm the notch where
         // nothing is drawn and refuse the pointer where it is.
        let activationRect = CGRect(
            x: screen.frame.midX - activationWidth / 2 + menuBarClearanceOffset,
            y: screen.frame.maxY - activationHeight,
            width: activationWidth,
            height: activationHeight
        )

        return activationRect.contains(location)
    }

    /// Cancels every long-lived task / event monitor this view owns. Called from
    /// `.onDisappear` and from `vm.onViewTeardown` on window close. Idempotent.
    private func performViewTeardown() {
        menuBarLayout.stopTracking()
        hoverTask?.cancel()
        dragLeaveWork?.cancel()
        dragLeaveWork = nil
        hoverIntentWatch.stop()
        stopHoverClickMonitor()
        removeStickyTerminalClickMonitor()
        stopHiddenEdgeHoverPolling()
        stopHiddenIslandPointerMonitor()
        cancelMusicControlWindowSync()
        hideMusicControlWindow()
        cancelMusicControlVisibilityTimer()
        clearMusicControlVisibilityDeadline()
        musicControlSuppressionTask?.cancel()
        isHoveringClosedMusicWaveformControl = false
    }

    /// While the pointer is over the island, checks every 100 ms that it is
    /// still there, for an island that resizes away from a pointer that does
    /// not move. Runs only while hovering. Upstream ran this loop all the time:
    /// once a second while nothing happened, 20 times a second with "hide
    /// until hover" -- which the pointer moves (`handleHiddenIslandPointerMove`) now
    /// cover.
    private func startHiddenEdgeHoverPolling() {
        guard hiddenEdgeHoverPollingTask == nil else { return }

        hiddenEdgeHoverPollingTask = Task { @MainActor in
            #if DEBUG
            // Foundation's NSLog, not the app's wrapper: that one drops
            // debug lines at the default log level, and a check build
            // must show these whatever the level is.
            var ticks = 0
            Foundation.NSLog("[OpenCardHover] poll started")
            #endif
            while !Task.isCancelled, self.isHovering, self.interactionsEnabled {
                #if DEBUG
                ticks += 1
                #endif
                if !self.shouldUseHiddenEdgeHoverPolling {
                    // Beside the neck no hover event comes: the pointer
                    // leaving the closed island's place is seen here.
                    self.releaseOpenBandFootprintIfLeft()
                    let stillInside: Bool
                    if self.showsOpenCard {
                        // Not the whole window: beside or below the card the
                        // pointer has left it. Outside the window the hover
                        // flag is stale: its exit event never came.
                        stillInside = OpenCardHover.stillInside(
                            hoverFlag: self.pointerOverIslandView,
                            pointerInsideWindow: self.isPointInsideNotchWindow(),
                            aboveCard: self.isPointerAboveOpenCard(),
                            onBandFootprint: self.isPointerOverOpenBandFootprint()
                        )
                        if !stillInside, self.pointerOverIslandView {
                            #if DEBUG
                            Foundation.NSLog("[OpenCardHover] hover flag dropped outside the window, set by %@",
                                  self.hoverFlagAssumed ? "the recheck" : "a hover event")
                            #endif
                            self.pointerOverIslandView = false
                            self.hoverFlagAssumed = false
                        }
                    } else if self.vm.notchState == .open {
                        stillInside = self.isPointInsideNotchWindow()
                    } else {
                        stillInside = self.pointerOverIslandView || self.isMouseOverClosedNotchHitArea()
                    }
                    if !stillInside {
                        self.hoverTask?.cancel()
                        self.stopHoverClickMonitor()
                        self.finishHoverExit()
                        break
                    }
                }

                try? await Task.sleep(for: .milliseconds(100))
            }

            self.hiddenEdgeHoverPollingTask = nil
            #if DEBUG
            Foundation.NSLog("[OpenCardHover] poll ended after %ld ticks", ticks)
            #endif
        }
    }

    /// The pointer watch runs only for "hide until hover": the island is off
    /// screen there, so no view of it can see the pointer. Otherwise hovering
    /// is the island's own `.onHover` (a tracking area), which costs nothing
    /// while the pointer is elsewhere; the ears beside the notch, which needed
    /// every pointer move of the session, are gone (measured: 2.4-2.8 % CPU
    /// with the mouse moving, 0.07 % without them).
    private var wantsHiddenIslandPointerMonitor: Bool {
        vm.notchState == .closed
            && activityGate.state.userPresent
            && shouldHideUntilHover
    }

    private func syncHiddenIslandPointerMonitor() {
        if wantsHiddenIslandPointerMonitor {
            startHiddenIslandPointerMonitor()
        } else {
            stopHiddenIslandPointerMonitor()
        }
    }

    /// Opens the hidden island when the pointer reaches the strip where it
    /// would be. Watches pointer moves only: no clicks are taken.
    private func startHiddenIslandPointerMonitor() {
        guard hiddenIslandPointerMonitors.isEmpty else { return }
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { _ in
            MainActor.assumeIsolated { self.handleHiddenIslandPointerMove() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
            MainActor.assumeIsolated { self.handleHiddenIslandPointerMove() }
            return event
        }
        hiddenIslandPointerMonitors = [global, local].compactMap { $0 }
    }

    private func stopHiddenIslandPointerMonitor() {
        hiddenIslandPointerMonitors.forEach(NSEvent.removeMonitor)
        hiddenIslandPointerMonitors = []
    }

    private func handleHiddenIslandPointerMove() {
        // "Hide until hover": the island is off screen, so only the strip
        // where it would be counts (upstream polled for it 20 times a second).
        guard vm.notchState == .closed, interactionsEnabled, shouldUseHiddenEdgeHoverPolling else { return }
        let hovering = hiddenHoverActivationContainsMouse(NSEvent.mouseLocation)
        if hovering != isHovering { handleHover(hovering) }
    }

    private func stopHiddenEdgeHoverPolling() {
        hiddenEdgeHoverPollingTask?.cancel()
        hiddenEdgeHoverPollingTask = nil
    }

    private func startHoverClickMonitor() {
        guard Defaults[.openNotchOnHover] else { return }
        guard !isConnectivityHUDVisible else { return }
        guard !recordingLiveActivityVisibleOnClosedNotch else { return }
        guard hoverClickMonitor == nil else { return }

        let handleClick: @Sendable () -> Void = { [weak vm, weak lockScreenManager] in
            Task { @MainActor in
                guard let vm, let lockScreenManager else { return }
                guard !lockScreenManager.isLocked else { return }
                guard vm.notchState == .closed else { return }
                guard !self.isConnectivityHUDVisible else { return }
                guard !self.recordingOpenGestureLocked else { return }
                guard !self.coordinator.isHoverOpenSuppressed else { return }
                guard self.isHovering else { return }
                // A click beside the island belongs to the menu bar item under it.
                guard IslandHoverZone.clickOpens(
                    onNotch: self.isMouseOverClosedNotchHitArea(),
                    overIsland: self.pointerOverIslandView
                ) else { return }
                guard !self.handleClosedMusicWaveformTapIfNeeded() else { return }
                if Defaults[.enableHaptics] {
                    self.triggerHapticIfAllowed()
                }
                self.openNotch()
            }
        }

        // Global monitor catches clicks outside the app window (e.g. when
        // the cursor is at the very top screen edge and the click goes to
        // the system rather than our panel).
        hoverClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { _ in
            handleClick()
        }

        // Local monitor catches clicks that DO hit our window — at the
        // screen edge SwiftUI's .onTapGesture may not fire reliably, but
        // the NSEvent local monitor will.
        hoverClickLocalMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { event in
            handleClick()
            return event
        }
    }

    private func stopHoverClickMonitor() {
        if let hoverClickMonitor {
            NSEvent.removeMonitor(hoverClickMonitor)
            self.hoverClickMonitor = nil
        }
        if let hoverClickLocalMonitor {
            NSEvent.removeMonitor(hoverClickLocalMonitor)
            self.hoverClickLocalMonitor = nil
        }
    }

    /// Installs the global outside-click monitor whenever the Terminal tab is open
    /// (e.g. keyboard-opened terminal), regardless of sticky mode.
    ///
    /// Sticky mode only controls whether the terminal closes when the cursor leaves
    /// the notch (see `shouldPreventAutoClose`).  An outside click should always close
    /// the terminal — this covers the case where the terminal is opened via the
    /// shortcut and the cursor never enters the notch, so there's no hover-out event
    /// to trigger the normal auto-close.
    ///
    /// While the cursor is hovering inside the notch, hover handling owns close
    /// behavior, so the monitor is not installed; it is re-synced on hover-out.
    private func syncStickyTerminalOutsideClickMonitor() {
        guard vm.notchState == .open, coordinator.currentView == .terminal, !isHovering else {
            removeStickyTerminalClickMonitor()
            return
        }
        installStickyTerminalClickMonitor()
    }

    private func installStickyTerminalClickMonitor() {
        guard stickyTerminalClickMonitor == nil else { return }
        stickyTerminalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown]) { [weak vm] _ in
            Task { @MainActor in
                guard let vm, vm.notchState == .open else { return }
                let clickLocation = NSEvent.mouseLocation
                if self.isPointInsideNotchWindow(clickLocation) {
                    return
                }
                vm.close()
            }
        }
    }

    private func removeStickyTerminalClickMonitor() {
        if let stickyTerminalClickMonitor {
            NSEvent.removeMonitor(stickyTerminalClickMonitor)
            self.stickyTerminalClickMonitor = nil
        }
    }

    // MARK: - Hover Management
    
    /// Handle hover state changes with debouncing
    private func handleHover(_ hovering: Bool) {
        // Open, the pointer coming into the panel (or off the closed island's
        // place beside the neck) lets that place go before anything below
        // asks whether the pointer is still on the island.
        releaseOpenBandFootprintIfLeft()
        // Ignore false hover-exit when the cursor is parked on the screen's top pixel.
        if !hovering, shouldRetainHoverAtScreenTopEdge() {
            return
        }
        // Leaving the drawn island for the strip below it keeps the hover.
        if !hovering, vm.notchState == .closed, isMouseOverClosedNotchHitArea() {
            return
        }
        // Open, so does the closed island's place beside the neck, where the
        // pointer that opened it still rests; leaving it for the menu bar is
        // the hover poll's to see.
        if !hovering, isPointerOverOpenBandFootprint() {
            return
        }

        hoverTask?.cancel()
        hoverIntentWatch.stop()

        if hovering {
            // Opened by the shortcut: the pointer has arrived, so the hover
            // logic decides when it closes, not the shortcut's 3 s timer.
            if vm.notchState == .open {
                AppDelegate.shared?.cancelPendingNotchAutoClose()
            }
            if !recordingLiveActivityVisibleOnClosedNotch {
                startHoverClickMonitor()
            }
            removeStickyTerminalClickMonitor()
        } else {
            stopHoverClickMonitor()
            if isHoveringClosedMusicWaveformControl {
                withAnimation(.smooth(duration: 0.16)) {
                    isHoveringClosedMusicWaveformControl = false
                }
            }
        }

        if hovering {
            withAnimation(.bouncy.speed(1.2)) {
                isHovering = true
            }
            startHiddenEdgeHoverPolling()

            guard vm.notchState == .closed,
                !isSneakPeekVisibleOnCurrentScreen,
                !isConnectivityHUDVisible,
                !recordingLiveActivityVisibleOnClosedNotch,
                IslandOpening.opensOnHover(openNotchOnHover: Defaults[.openNotchOnHover]) else { return }

            startHoverIntentWatch()
        } else {
            hoverTask = Task {
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled else { return }

                await MainActor.run {
                    if self.shouldRetainHoverAtScreenTopEdge() {
                        return
                    }
                    // From the card up to the notch the pointer is still on
                    // the island; the hover poll sees it leave for the menus.
                    if self.isPointerAboveOpenCard() {
                        return
                    }
                    self.finishHoverExit()
                }
            }
        }
    }

    /// Watches the pointer on the closed island until it stops on the notch
    /// (`IslandHoverIntent`), from its moves only: no timer runs while it is
    /// elsewhere or resting off the notch, one check follows its last move.
    private func startHoverIntentWatch() {
        let watch = hoverIntentWatch
        watch.stop()
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved]) { _ in
            MainActor.assumeIsolated { self.hoverIntentPointerMoved() }
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
            MainActor.assumeIsolated { self.hoverIntentPointerMoved() }
            return event
        }
        watch.monitors = [global, local].compactMap { $0 }
        hoverIntentPointerMoved()
    }

    private func hoverIntentPointerMoved() {
        let watch = hoverIntentWatch
        guard !watch.monitors.isEmpty else { return }
        guard isHovering, vm.notchState == .closed, interactionsEnabled else {
            watch.stop()
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        let location = NSEvent.mouseLocation
        let delay = Defaults[.minimumHoverDuration]
        watch.intent.record(location, at: now, onNotch: isMouseOverClosedNotchHitArea(location), extraDelay: delay)
        watch.check?.cancel()
        watch.check = nil
        if watch.intent.rests(at: now, extraDelay: delay) {
            watch.stop()
            openOnHoverIntent()
            return
        }
        // Off the notch the next move decides; on it, so does its stillness.
        guard !watch.intent.samples.isEmpty else { return }
        let check = DispatchWorkItem { MainActor.assumeIsolated { self.hoverIntentPointerMoved() } }
        watch.check = check
        // 5 ms past the rest time, so the check never lands a hair before it.
        DispatchQueue.main.asyncAfter(deadline: .now() + IslandHoverIntent.restTime(extraDelay: delay) + 0.005, execute: check)
    }

    private func openOnHoverIntent() {
        guard vm.notchState == .closed,
              isHovering,
              interactionsEnabled,
              !recordingManager.isRecording,
              !recordingLiveActivityVisibleOnClosedNotch,
              !isSneakPeekVisibleOnCurrentScreen,
              !isConnectivityHUDVisible,
              !coordinator.isHoverOpenSuppressed,
              IslandOpening.opensOnHover(openNotchOnHover: Defaults[.openNotchOnHover]) else { return }

        if enableTimerFeature && timerDisplayMode == .tab && timerManager.isTimerActive {
            withAnimation(.smooth) {
                coordinator.currentView = .timer
            }
        }
        // The tap comes with the opening, not with every pass over the notch.
        if Defaults[.enableHaptics] {
            triggerHapticIfAllowed()
        }
        openNotch()
    }

    /// Open as the card, whether the pointer is above it and still on the
    /// island's window: in the notch's column or the gap under the menu bar.
    private func isPointerAboveOpenCard(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard showsOpenCard,
              let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName })
        else { return false }
        return IslandCard.isAboveCard(location, screenFrame: screen.frame, bandHeight: neckBandHeight)
            && isPointInsideNotchWindow(location)
    }

    private func finishHoverExit() {
        // The hover poll ends hovers no hover event ends (out through the
        // strip below the notch): the pointer watch goes with them.
        hoverIntentWatch.stop()
        withAnimation(.bouncy.speed(1.2)) {
            isHovering = false
        }

        if vm.notchState == .open && !shouldPreventAutoClose() {
            vm.close()
        } else if vm.notchState == .open
                    && Defaults[.terminalStickyMode]
                    && coordinator.currentView == .terminal {
            // Re-sync monitor state through one code path to avoid
            // monitor lifecycle races between hover and state updates.
            syncStickyTerminalOutsideClickMonitor()
        }
    }

    private func shouldRetainHoverAtScreenTopEdge(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName }) else {
            return false
        }
        guard isHovering || vm.notchState == .open else { return false }
        guard location.y >= screen.frame.maxY - 1.5 else { return false }

        if vm.notchState == .open {
            return isPointInsideNotchWindow(location)
        }
        return isMouseOverClosedNotchHitArea(location)
    }

    /// The closed island's hit area: the notch and 6 pt below it, where a
    /// click opens it and a hover stays (`IslandHoverZone.clickArea`; the
    /// drawn island, wings included, is its own `.onHover`).
    private func isMouseOverClosedNotchHitArea(_ location: NSPoint = NSEvent.mouseLocation) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.localizedName == currentScreenName }) else {
            return false
        }
        return IslandHoverZone.contains(closedNotchHitArea(on: screen), location)
    }

    /// The hit area around the closed notch on `screen`; `surfaceWidth`
    /// widens it to the drawn black surface (the wings with music).
    private func closedNotchHitArea(on screen: NSScreen, surfaceWidth: CGFloat = 0) -> CGRect {
        let closedHeight = vm.effectiveClosedNotchHeight
        let closedWidth = max(vm.closedNotchSize.width, 96)
        let recordingSize = recordingHUDLayout.size(
            closedNotchSize: vm.closedNotchSize,
            effectiveClosedNotchHeight: vm.effectiveClosedNotchHeight
        )
        let height = max(closedHeight, recordingSize?.height ?? 0)
            + PinnedLyricsView.reservedHeight(isEligible: pinnedLyricsVisible,
                availability: musicManager.lyricsAvailability, context: pinnedLyricContext)
        let width = max(closedWidth, recordingSize?.width ?? 0, surfaceWidth)
        // Same shift the content is drawn with, so the hit area stays under it.
        let notch = IslandHoverZone.notchRect(screenFrame: screen.frame, width: width, height: height, xOffset: menuBarClearanceOffset)
        return IslandHoverZone.clickArea(around: notch)
    }

    private func isPointInsideNotchWindow(_ point: CGPoint = NSEvent.mouseLocation) -> Bool {
        if let appDelegate = AppDelegate.shared {
            if Defaults[.showOnAllDisplays] {
                return appDelegate.windows.values.contains(where: { islandWindowContainsPoint($0, point) })
            }
            if let window = appDelegate.window {
                return islandWindowContainsPoint(window, point)
            }
        }

        return NSApp.windows.contains(where: { frameContainsPointIncludingTopEdge($0.frame, point) })
    }

    /// The island's window, less the menu bar beside the open neck: that
    /// band belongs to the menus (`OpenIslandNeck`), so the pointer or a
    /// click there is outside the island, unless it still rests on the
    /// closed island it opened from (`openBandFootprint`).
    private func islandWindowContainsPoint(_ window: NSWindow, _ point: CGPoint) -> Bool {
        guard frameContainsPointIncludingTopEdge(window.frame, point) else { return false }
        guard let screen = window.screen ?? NSScreen.screens.first(where: { $0.frame.intersects(window.frame) }) else {
            return true
        }
        return OpenIslandNeck.windowContains(
            point,
            windowFrame: window.frame,
            screenFrame: screen.frame,
            bandHeight: OpenIslandNeck.bandHeight(forScreenNamed: screen.localizedName),
            neckOuterWidth: OpenIslandNeck.outerWidth(
                closedNotchWidth: getClosedNotchSize(screen: screen.localizedName).width
            ),
            footprint: openBandFootprint
        )
    }

    /// `CGRect.contains` is half-open on max edges; the top pixel needs inclusive maxY.
    private func frameContainsPointIncludingTopEdge(_ frame: CGRect, _ point: CGPoint) -> Bool {
        point.x >= frame.minX && point.x <= frame.maxX
            && point.y >= frame.minY && point.y <= frame.maxY
    }
    
    /// Track-level reservation. A sneak peek hides only the overlaid words.
    private var pinnedLyricsVisible: Bool {
        PinnedLyricsView.shouldReserve(
            lyricsEnabled: enableLyrics,
            pinEnabled: pinLyricsWhenClosed,
            surfaceEligible: vm.notchState == .closed && !vm.hideOnClosed
                && !lockScreenManager.isLocked && musicManager.isPlaying,
            availability: musicManager.lyricsAvailability
        )
    }

    // Helper function to check if any popovers are active
    private func hasAnyActivePopovers() -> Bool {
     return vm.isBatteryPopoverActive || 
         vm.isClipboardPopoverActive || 
         vm.isColorPickerPopoverActive || 
         vm.isStatsPopoverActive ||
         vm.isPerAppVolumePopoverActive ||
         vm.isCaffeinatePopoverActive ||
         vm.isMoreMenuActive ||
         vm.isMediaOutputPopoverActive ||
         vm.isReminderPopoverActive
    }

    private func shouldPreventAutoClose() -> Bool {
        // Dragging a shelf item out necessarily takes the cursor off the notch.
        // Without this, the hover-exit timer closes the panel mid-drag, tearing
        // down the NSView that is acting as the drag source and cancelling the
        // session — an independent second cause of "drag-out doesn't work".
        coordinator.firstLaunch || hasAnyActivePopovers() || vm.isAutoCloseSuppressed || ShelfSelectionModel.shared.isDragging || ClipboardManager.shared.isDraggingItem || ScreenshotShelfManager.shared.isDragging || SharingStateManager.shared.preventNotchClose || (Defaults[.terminalStickyMode] && coordinator.currentView == .terminal)
    }
    
    // Helper to prevent rapid haptic feedback
    private func triggerHapticIfAllowed() {
        let now = Date()
        if now.timeIntervalSince(lastHapticTime) > 0.3 { // Minimum 300ms between haptics
            haptics.toggle()
            lastHapticTime = now
        }
    }
    
    // Helper to check if stats tab has 4+ graphs (needs expanded height)
    private func enabledStatsGraphCount() -> Int {
        var enabledCount = 0
        if showCpuGraph { enabledCount += 1 }
        if showMemoryGraph { enabledCount += 1 }
        if showGpuGraph { enabledCount += 1 }
        if showNetworkGraph { enabledCount += 1 }
        if showDiskGraph { enabledCount += 1 }
        return enabledCount
    }

    private func statsRowCount() -> Int {
        let count = enabledStatsGraphCount()
        if count == 0 { return 0 }
        return count <= 3 ? 1 : 2
    }

    private func currentExtensionTabPayload() -> ExtensionNotchExperiencePayload? {
        guard Defaults[.enableThirdPartyExtensions],
              Defaults[.enableExtensionNotchExperiences],
              Defaults[.enableExtensionNotchTabs] else {
            return nil
        }
        if let selectedID = coordinator.selectedExtensionExperienceID,
           let payload = extensionNotchExperienceManager.payload(experienceID: selectedID) {
            return payload
        }
        return extensionNotchExperienceManager.highestPriorityTabPayload()
    }

    private func extensionTabPreferredHeight(baseSize: CGSize) -> CGFloat? {
        guard let preferred = currentExtensionTabPayload()?.descriptor.tab?.preferredHeight else {
            return nil
        }
        let minHeight = baseSize.height
        let maxHeight = baseSize.height + statsAdditionalRowHeight
        return min(max(preferred, minHeight), maxHeight)
    }

    
    // MARK: - Gesture Handling
    
    private func handleDownGesture(translation: CGFloat, phase: NSEvent.Phase) {
        handleScrollGesture(isDownward: true, translation: translation, phase: phase)
    }
    
    private func handleUpGesture(translation: CGFloat, phase: NSEvent.Phase) {
        handleScrollGesture(isDownward: false, translation: translation, phase: phase)
    }

    private func handleScrollGesture(isDownward: Bool, translation: CGFloat, phase: NSEvent.Phase) {
        let reverse = Defaults[.reverseScrollGestures]
        let shouldOpen = isDownward ? !reverse : reverse

        if shouldOpen {
            handleOpenScrollGesture(translation: translation, phase: phase)
        } else {
            guard Defaults[.closeGestureEnabled] else { return }
            handleCloseScrollGesture(translation: translation, phase: phase)
        }
    }

    private func handleOpenScrollGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .closed else { return }
        guard !recordingOpenGestureLocked else { return }

        withAnimation(.smooth) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * 20
        }

        if phase == .ended {
            withAnimation(.smooth) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            if Defaults[.enableHaptics] {
                triggerHapticIfAllowed()
            }
            withAnimation(.smooth) {
                gestureProgress = .zero
            }
            openNotch()
        }
    }

    private var recordingOpenGestureLocked: Bool {
        recordingLiveActivityVisibleOnClosedNotch
    }

    private func handleCloseScrollGesture(translation: CGFloat, phase: NSEvent.Phase) {
        guard vm.notchState == .open, !vm.isHoveringCalendar, !vm.isScrollGestureActive else { return }

        withAnimation(.smooth) {
            gestureProgress = (translation / Defaults[.gestureSensitivity]) * -20
        }

        if phase == .ended {
            withAnimation(.smooth) {
                gestureProgress = .zero
            }
        }

        if translation > Defaults[.gestureSensitivity] {
            withAnimation(.smooth) {
                gestureProgress = .zero
                isHovering = false
            }
            vm.close()

            if Defaults[.enableHaptics] {
                triggerHapticIfAllowed()
            }
        }
    }

    private func handleSkipGesture(direction: MusicManager.SkipDirection, translation: CGFloat, phase: NSEvent.Phase) {
        if phase == .ended {
            skipGestureActiveDirection = nil
            return
        }

        guard canPerformSkipGesture() else {
            skipGestureActiveDirection = nil
            return
        }

        if skipGestureActiveDirection == nil && translation > Defaults[.gestureSensitivity] {
            let effectiveDirection: MusicManager.SkipDirection
            if Defaults[.reverseSwipeGestures] {
                effectiveDirection = direction == .forward ? .backward : .forward
            } else {
                effectiveDirection = direction
            }
            skipGestureActiveDirection = effectiveDirection

            if Defaults[.enableHaptics] {
                triggerHapticIfAllowed()
            }

            musicManager.handleSkipGesture(direction: effectiveDirection)
        }
    }

    private func canPerformSkipGesture() -> Bool {
        let canSkipInOpenHome = vm.notchState == .open && coordinator.currentView == .home
        // Luoto: also with hover opening on (upstream: only without it).
        let canSkipInClosedMusic = isClosedMusicGestureContext

        return enableHorizontalMusicGestures
            && (canSkipInOpenHome || canSkipInClosedMusic)
            && (!musicManager.isPlayerIdle || musicManager.bundleIdentifier != nil)
            && !lockScreenManager.isLocked
            && !hasAnyActivePopovers()
            && !vm.isHoveringCalendar
            && !vm.isScrollGestureActive
    }

    private func handleMusicControlPlaybackChange(isPlaying: Bool) {
        guard musicControlWindowEnabled else { return }

        if isPlaying {
            clearMusicControlVisibilityDeadline()
            requestMusicControlWindowSyncIfHidden()
        } else {
            extendMusicControlVisibilityAfterPause()
        }
    }

    private func handleMusicControlIdleChange(isIdle: Bool) {
        guard musicControlWindowEnabled else { return }

        if isIdle {
            if musicControlVisibilityDeadline == nil {
                extendMusicControlVisibilityAfterPause()
            }
        } else if musicManager.isPlaying {
            clearMusicControlVisibilityDeadline()
        }
    }

    private func handleStandardMediaControlsAvailabilityChange() {
        guard musicControlWindowEnabled else {
            hideMusicControlWindow()
            return
        }

        if standardMediaControlsActive {
            if musicManager.isPlaying || !musicManager.isPlayerIdle {
                clearMusicControlVisibilityDeadline()
            }
            enqueueMusicControlWindowSync(forceRefresh: true)
        } else {
            cancelMusicControlWindowSync()
            hideMusicControlWindow()
            clearMusicControlVisibilityDeadline()
            hasPendingMusicControlSync = false
            pendingMusicControlForceRefresh = false
        }
    }

    private func extendMusicControlVisibilityAfterPause() {
        let deadline = Date().addingTimeInterval(musicControlPauseGrace)
        musicControlVisibilityDeadline = deadline
        scheduleMusicControlVisibilityCheck(deadline: deadline)
        requestMusicControlWindowSyncIfHidden()
    }

    private func clearMusicControlVisibilityDeadline() {
        musicControlVisibilityDeadline = nil
        cancelMusicControlVisibilityTimer()
    }

    private func scheduleMusicControlVisibilityCheck(deadline: Date) {
        cancelMusicControlVisibilityTimer()

        let interval = max(0, deadline.timeIntervalSinceNow)

        musicControlHideTask = Task.detached(priority: .background) { [interval] in
            if interval > 0 {
                let nanoseconds = UInt64(interval * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                if let currentDeadline = musicControlVisibilityDeadline, currentDeadline <= Date() {
                    musicControlVisibilityDeadline = nil
                }

                enqueueMusicControlWindowSync(forceRefresh: false)

                musicControlHideTask = nil
            }
        }
    }

    private func cancelMusicControlVisibilityTimer() {
        musicControlHideTask?.cancel()
        musicControlHideTask = nil
    }

    private func musicControlVisibilityIsActive() -> Bool {
        if musicManager.isPlaying {
            return true
        }

        guard let deadline = musicControlVisibilityDeadline else { return false }
        return Date() <= deadline
    }

    private func suppressMusicControlWindowUpdates() {
        isMusicControlWindowSuppressed = true
        musicControlSuppressionTask?.cancel()
        musicControlSuppressionTask = nil
    }

    private func releaseMusicControlWindowUpdates(after delay: TimeInterval) {
        musicControlSuppressionTask?.cancel()
        musicControlSuppressionTask = Task { [delay] in
            if delay > 0 {
                let nanoseconds = UInt64(delay * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                if vm.notchState == .closed && !lockScreenManager.isLocked && !isMusicHUDDeferredAfterUnlock {
                    isMusicControlWindowSuppressed = false
                    triggerPendingMusicControlSyncIfNeeded()
                } else {
                    isMusicControlWindowSuppressed = true
                }
                musicControlSuppressionTask = nil
            }
        }
    }

    private func triggerPendingMusicControlSyncIfNeeded() {
        guard hasPendingMusicControlSync else { return }

        let shouldForce = pendingMusicControlForceRefresh
        hasPendingMusicControlSync = false
        pendingMusicControlForceRefresh = false

        logMusicControlEvent("Flushing pending floating window sync (force: \(shouldForce))")
        scheduleMusicControlWindowSync(forceRefresh: shouldForce, bypassSuppression: true)
    }

    private func shouldDeferMusicControlSync() -> Bool {
        vm.notchState != .closed
            || lockScreenManager.isLocked
            || isMusicHUDDeferredAfterUnlock
            || isMusicControlWindowSuppressed
    }

    private func enqueueMusicControlWindowSync(forceRefresh: Bool, delay: TimeInterval = 0) {
        if shouldDeferMusicControlSync() {
            hasPendingMusicControlSync = true
            if forceRefresh {
                pendingMusicControlForceRefresh = true
            }
            logMusicControlEvent("Queued floating window sync (force: \(forceRefresh)) while deferred")
            return
        }

        logMusicControlEvent("Scheduling floating window sync (force: \(forceRefresh), delay: \(delay))")
        scheduleMusicControlWindowSync(forceRefresh: forceRefresh, delay: delay)
    }

    private func shouldShowMusicControlWindow() -> Bool {
        guard musicControlWindowEnabled,
              coordinator.musicLiveActivityEnabled,
              standardMediaControlsActive,
              vm.notchState == .closed,
              !vm.hideOnClosed,
              !lockScreenManager.isLocked,
              !isMusicHUDDeferredAfterUnlock,
              !isMusicControlWindowSuppressed else {
            return false
        }

        return musicControlVisibilityIsActive()
    }

    private func scheduleMusicControlWindowSync(forceRefresh: Bool, delay: TimeInterval = 0, bypassSuppression: Bool = false) {
        #if os(macOS)
        cancelMusicControlWindowSync()

        guard shouldShowMusicControlWindow() else {
            hasPendingMusicControlSync = false
            pendingMusicControlForceRefresh = false
            hideMusicControlWindow()
            return
        }

        if !bypassSuppression && (isMusicControlWindowSuppressed || lockScreenManager.isLocked || isMusicHUDDeferredAfterUnlock) {
            hasPendingMusicControlSync = true
            if forceRefresh {
                pendingMusicControlForceRefresh = true
            }
            return
        }

        hasPendingMusicControlSync = false
        pendingMusicControlForceRefresh = false

        let syncDelay = max(0, delay)

        pendingMusicControlTask = Task.detached(priority: .userInitiated) { [forceRefresh, syncDelay] in
            if syncDelay > 0 {
                let nanoseconds = UInt64(syncDelay * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanoseconds)
            }

            guard !Task.isCancelled else { return }

            await MainActor.run {
                if shouldShowMusicControlWindow() {
                    logMusicControlEvent("Running floating window sync (force: \(forceRefresh))")
                    syncMusicControlWindow(forceRefresh: forceRefresh)
                } else {
                    logMusicControlEvent("Skipping floating window sync (conditions changed)")
                    hideMusicControlWindow()
                }

                pendingMusicControlTask = nil
            }
        }
        #endif
    }

    private func cancelMusicControlWindowSync() {
        pendingMusicControlTask?.cancel()
        pendingMusicControlTask = nil
    }

    #if os(macOS)
    private struct MusicControlWindowContentKey: Hashable {
        let isPlaying: Bool
        let isPlayerIdle: Bool
        let bundleIdentifier: String?
        let skipBehavior: String
        let skipGestureToken: Int?
    }

    private var musicControlWindowContentRevision: AnyHashable {
        AnyHashable(
            MusicControlWindowContentKey(
                isPlaying: musicManager.isPlaying,
                isPlayerIdle: musicManager.isPlayerIdle,
                bundleIdentifier: musicManager.bundleIdentifier,
                skipBehavior: Defaults[.musicSkipBehavior].rawValue,
                skipGestureToken: musicManager.skipGesturePulse?.token
            )
        )
    }

    private func currentMusicControlWindowMetrics() -> MusicControlWindowMetrics {
        MusicControlWindowMetrics(
            notchHeight: max(vm.closedNotchSize.height, vm.effectiveClosedNotchHeight),
            notchWidth: vm.closedNotchSize.width,
            rightWingWidth: max(0, vm.effectiveClosedNotchHeight - 12 + gestureProgress / 2),
            cornerRadius: activeCornerRadiusInsets.closed.bottom,
            spacing: 36,
            contentRevision: musicControlWindowContentRevision
        )
    }

    private func syncMusicControlWindow(forceRefresh: Bool = false) {
        let notchAvailable = vm.effectiveClosedNotchHeight > 0 && vm.closedNotchSize.width > 0
        let targetVisible = shouldShowMusicControlWindow() && notchAvailable

        if targetVisible {
            let metrics = currentMusicControlWindowMetrics()
            if !isMusicControlWindowVisible {
                let didPresent = MusicControlWindowManager.shared.present(using: vm, metrics: metrics)
                isMusicControlWindowVisible = didPresent
            } else if forceRefresh {
                let didRefresh = MusicControlWindowManager.shared.refresh(using: vm, metrics: metrics)
                if !didRefresh {
                    MusicControlWindowManager.shared.hide()
                    isMusicControlWindowVisible = false
                }
            }
        } else if isMusicControlWindowVisible {
            MusicControlWindowManager.shared.hide()
            isMusicControlWindowVisible = false
        }
    }

    private func hideMusicControlWindow() {
        if isMusicControlWindowVisible {
            MusicControlWindowManager.shared.hide()
            isMusicControlWindowVisible = false
        }
    }
    #else
    private func syncMusicControlWindow(forceRefresh: Bool = false) {}

    private func hideMusicControlWindow() {}
    #endif

    private func shouldFixSizeForSneakPeek() -> Bool {
        guard isSneakPeekVisibleOnCurrentScreen else { return false }
        let style = resolvedSneakPeekStyle()
        
        // Check for extension sneak peek
        if case .extensionLiveActivity = coordinator.sneakPeek.type {
            return vm.notchState == .closed && style == .standard
        }
        
        // Original logic for other types
        let isMusicSneak = coordinator.sneakPeek.type == .music && vm.notchState == .closed && !vm.hideOnClosed && style == .standard
        let isTimerSneak = coordinator.sneakPeek.type == .timer && !vm.hideOnClosed && style == .standard
        let isReminderSneak = coordinator.sneakPeek.type == .reminder && !vm.hideOnClosed && style == .standard
        let isOtherSneak = coordinator.sneakPeek.type != .music && coordinator.sneakPeek.type != .timer && coordinator.sneakPeek.type != .reminder && vm.notchState == .closed
        
        return isMusicSneak || isTimerSneak || isReminderSneak || isOtherSneak
    }

    private func resolvedSneakPeekStyle() -> SneakPeekStyle {
        if case .extensionLiveActivity = coordinator.sneakPeek.type {
            return .standard
        }
        return coordinator.sneakPeek.styleOverride ?? Defaults[.sneakPeekStyles]
    }
}

private enum MusicSecondaryLiveActivity: Equatable {
    case timer
    case reminder(ReminderLiveActivityManager.ReminderEntry)
    case recording
    case focus(FocusModeType)
    case capsLock(showLabel: Bool)
    case extensionPayload(ExtensionLiveActivityPayload)
    case shelf(count: Int)
    case clipboardPaused
    case keepAwake

    var id: String {
        switch self {
        case .timer:
            return "timer"
        case .reminder(let entry):
            return "reminder-\(entry.id)"
        case .recording:
            return "recording"
        case .focus(let mode):
            return "focus-\(mode.rawValue)"
        case .capsLock(let showLabel):
            return showLabel ? "caps-lock-label" : "caps-lock-icon"
        case .extensionPayload(let payload):
            return "extension-\(payload.id)"
        case .shelf(let count):
            return "shelf-\(count)"
        case .clipboardPaused:
            return "clipboard-paused"
        case .keepAwake:
            return "keep-awake"
        }
    }
}

private struct MusicTimerSupplementView: View {
    @ObservedObject var timerManager: TimerManager
    let accentColor: Color
    let showsCountdown: Bool
    let showsProgress: Bool
    let progressStyle: TimerProgressStyle
    let notchHeight: CGFloat

    private var clampedProgress: Double {
        min(max(timerManager.progress, 0), 1)
    }

    private var showsRingProgress: Bool {
        showsProgress && progressStyle == .ring
    }

    private var showsBarProgress: Bool {
        showsProgress && progressStyle == .bar
    }

    private var countdownText: String {
        timerManager.formattedRemainingTime()
    }

    private var countdownTextWidth: CGFloat {
        max(1, TimerSupplementMetrics.countdownTextWidth(for: countdownText))
    }

    private var countdownFrameWidth: CGFloat {
        TimerSupplementMetrics.countdownFrameWidth(for: countdownText)
    }

    private var timerNameFrameWidth: CGFloat {
        TimerSupplementMetrics.timerNameFrameWidth(for: timerManager.timerName)
    }

    private var ringDiameter: CGFloat {
        max(min(notchHeight - 4, 26), 20)
    }

    var body: some View {
        HStack(spacing: showsRingProgress && showsCountdown ? 8 : 0) {
            if showsRingProgress {
                ringView
            }

            if showsCountdown {
                countdownStack
            } else if showsBarProgress {
                standaloneBarView
            } else {
                timerNameView
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var countdownStack: some View {
        VStack(alignment: .trailing, spacing: showsBarProgress ? 4 : 0) {
            Text(countdownText)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundColor(timerManager.isOvertime ? .red : .white)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .contentTransition(.numericText())
                .animation(.smooth(duration: 0.25), value: timerManager.remainingTime)
                .frame(width: countdownFrameWidth, alignment: .trailing)

            if showsBarProgress {
                barView(width: countdownTextWidth)
            }
        }
        .padding(.trailing, 2)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var ringView: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.18), lineWidth: 3)
            Circle()
                .trim(from: 0, to: clampedProgress)
                .stroke(accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.25), value: clampedProgress)
        }
        .frame(width: ringDiameter, height: ringDiameter)
        .frame(width: max(ringDiameter + 4, 30), height: notchHeight, alignment: .center)
    }

    private var standaloneBarView: some View {
        barView(width: 68)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var timerNameView: some View {
        Text(timerManager.timerName)
            .font(.system(size: 12, weight: .medium))
            .foregroundColor(.white)
            .lineLimit(1)
            .frame(width: timerNameFrameWidth, alignment: .trailing)
    }

    private func barView(width: CGFloat) -> some View {
        Capsule()
            .fill(Color.white.opacity(0.15))
            .frame(width: width, height: 4)
            .overlay(alignment: .leading) {
                Capsule()
                    .fill(accentColor)
                    .frame(width: width * max(0, CGFloat(clampedProgress)), height: 4)
                    .animation(.smooth(duration: 0.25), value: clampedProgress)
            }
    }

}

private struct MusicReminderSupplementView: View {
    let entry: ReminderLiveActivityManager.ReminderEntry
    let now: Date
    let style: ReminderPresentationStyle
    let accent: Color
    let notchHeight: CGFloat

    var body: some View {
        Group {
            switch style {
            case .ringCountdown:
                ringCountdownView
            case .digital:
                digitalCountdownView
            case .minutes:
                minutesCountdownView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }

    private var ringCountdownView: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.15), lineWidth: 3)
            Circle()
                .trim(from: 0, to: progressValue)
                .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.smooth(duration: 0.25), value: progressValue)
        }
        .frame(width: ringDiameter, height: ringDiameter)
        .frame(width: max(ringDiameter + 4, 26), height: notchHeight, alignment: .center)
    }

    private var digitalCountdownView: some View {
        Text(digitalCountdownText)
            .font(.system(size: 15, weight: .semibold, design: .monospaced))
            .foregroundColor(accent)
            .contentTransition(.numericText())
            .animation(.smooth(duration: 0.25), value: digitalCountdownText)
            .frame(width: digitalFrameWidth, alignment: .trailing)
            .frame(height: notchHeight, alignment: .center)
    }

    private var minutesCountdownView: some View {
        Text(minutesCountdownText)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(accent)
            .frame(width: minutesFrameWidth, alignment: .trailing)
            .frame(height: notchHeight, alignment: .center)
    }

    private var progressValue: Double {
        guard entry.leadTime > 0 else { return 1 }
        let remaining = max(entry.event.start.timeIntervalSince(now), 0)
        let elapsed = entry.leadTime - remaining
        return min(max(elapsed / entry.leadTime, 0), 1)
    }

    private var digitalCountdownText: String {
        ReminderSupplementMetrics.digitalCountdownText(for: entry, now: now)
    }

    private var minutesCountdownText: String {
        ReminderSupplementMetrics.minutesCountdownText(for: entry, now: now)
    }

    private var ringDiameter: CGFloat {
        ReminderSupplementMetrics.ringDiameter(for: notchHeight)
    }

    private var digitalFrameWidth: CGFloat {
        ReminderSupplementMetrics.digitalFrameWidth(for: digitalCountdownText)
    }

    private var minutesFrameWidth: CGFloat {
        ReminderSupplementMetrics.minutesFrameWidth(for: minutesCountdownText)
    }
}

private struct MusicCapsLockLabelView: View {
    let color: Color

    var body: some View {
        Text("Caps Lock")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(color)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .contentTransition(.opacity)
    }
}

#if canImport(AppKit)
private typealias MusicSupplementFont = NSFont
#elseif canImport(UIKit)
private typealias MusicSupplementFont = UIFont
#endif

private enum TimerSupplementMetrics {
    static func countdownTextWidth(for text: String) -> CGFloat {
        // Measure with a fully monospaced font (matching the `.monospaced` design used
        // to render) so hour-format times like 1:00:00 aren't under-measured and clipped.
        musicMeasureText(text, font: MusicSupplementFont.monospacedSystemFont(ofSize: 13, weight: .semibold))
    }

    static func countdownFrameWidth(for text: String) -> CGFloat {
        max(countdownTextWidth(for: text) + 16, 72)
    }

    static func timerNameFrameWidth(for text: String) -> CGFloat {
        guard !text.isEmpty else { return 64 }
        let width = musicMeasureText(text, font: MusicSupplementFont.systemFont(ofSize: 12, weight: .medium))
        return max(width + 14, 64)
    }
}

private enum ReminderSupplementMetrics {
    static func digitalCountdownText(for entry: ReminderLiveActivityManager.ReminderEntry, now: Date) -> String {
        let remaining = max(entry.event.start.timeIntervalSince(now), 0)
        let totalSeconds = Int(remaining.rounded(.down))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func minutesCountdownText(for entry: ReminderLiveActivityManager.ReminderEntry, now: Date) -> String {
        let remaining = max(entry.event.start.timeIntervalSince(now), 0)
        let minutes = max(1, Int(ceil(remaining / 60)))
        return minutes == 1 ? "in 1 min" : "in \(minutes) min"
    }

    static func digitalFrameWidth(for text: String) -> CGFloat {
        let width = musicMeasureText(text, font: MusicSupplementFont.monospacedDigitSystemFont(ofSize: 15, weight: .semibold))
        return max(width + 18, 76)
    }

    static func minutesFrameWidth(for text: String) -> CGFloat {
        let width = musicMeasureText(text, font: MusicSupplementFont.systemFont(ofSize: 13, weight: .semibold))
        return max(width + 18, 88)
    }

    static func ringDiameter(for notchHeight: CGFloat) -> CGFloat {
        max(min(notchHeight - 12, 22), 16)
    }
}

private func musicMeasureText(_ text: String, font: MusicSupplementFont) -> CGFloat {
    guard !text.isEmpty else { return 0 }
    let attributes: [NSAttributedString.Key: Any] = [.font: font]
    return CGFloat(ceil(NSAttributedString(string: text, attributes: attributes).size().width))
}

