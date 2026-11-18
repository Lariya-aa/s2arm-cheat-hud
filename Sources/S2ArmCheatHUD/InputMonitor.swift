import Cocoa
import Carbon.HIToolbox
import GameController

final class InputMonitor {
    var onTogglePanel: (() -> Void)?
    var onMoveSelection: ((Int) -> Void)?
    var onAdjustHorizontal: ((Bool) -> Void)?
    var onCyclePreset: ((Bool) -> Void)?
    var onConfirm: (() -> Void)?
    var onCancel: (() -> Void)?
    var isPanelVisible: (() -> Bool)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var padTimer: Timer?

    // Edge-detection state for DualSense / Extended Gamepad
    private var comboHoldTicks: Int = 0
    private var comboTriggeredThisHold: Bool = false
    private var prevUp = false
    private var prevDown = false
    private var prevLeft = false
    private var prevRight = false
    private var prevL1 = false
    private var prevR1 = false
    private var prevConfirm = false
    private var prevCancel = false

    private static weak var sharedInstance: InputMonitor?

    init() {
        Self.sharedInstance = self
    }

    func start() {
        registerGlobalHotKey()
        startGamepadPolling()
    }

    func stop() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        padTimer?.invalidate()
        padTimer = nil
    }

    /// Registers Option + Z (⌥Z) via Carbon RegisterEventHotKey (works over fullscreen games without TCC Accessibility prompts).
    private func registerGlobalHotKey() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let callback: EventHandlerUPP = { _, _, _ in
            DispatchQueue.main.async {
                InputMonitor.sharedInstance?.onTogglePanel?()
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        let hotKeyID = EventHotKeyID(signature: OSType(0x5332_4143), id: 1) // "S2AC"
        RegisterEventHotKey(
            UInt32(kVK_ANSI_Z),
            UInt32(optionKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    private func startGamepadPolling() {
        if #available(macOS 11.3, *) {
            GCController.shouldMonitorBackgroundEvents = true
        }

        padTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.pollControllers()
        }
    }

    private func pollControllers() {
        guard let pad = activeExtendedGamepad() else {
            resetPadState()
            return
        }

        let l3 = pad.leftThumbstickButton?.isPressed ?? false
        let r3 = pad.rightThumbstickButton?.isPressed ?? false
        let shareOrMinus = pad.buttonOptions?.isPressed ?? false

        // Summon / dismiss combo: Hold L3 + R3 (or Share/Minus + R3) for ~0.15s (9 ticks @ 60Hz)
        let comboPressed = (l3 && r3) || (shareOrMinus && r3)
        if comboPressed {
            comboHoldTicks += 1
            if comboHoldTicks >= 9 && !comboTriggeredThisHold {
                comboTriggeredThisHold = true
                onTogglePanel?()
            }
            return
        } else {
            comboHoldTicks = 0
            comboTriggeredThisHold = false
        }

        guard isPanelVisible?() == true else {
            prevUp = pad.dpad.up.isPressed
            prevDown = pad.dpad.down.isPressed
            prevLeft = pad.dpad.left.isPressed
            prevRight = pad.dpad.right.isPressed
            prevL1 = pad.leftShoulder.isPressed
            prevR1 = pad.rightShoulder.isPressed
            prevConfirm = pad.buttonA.isPressed
            prevCancel = pad.buttonB.isPressed
            return
        }

        let up = pad.dpad.up.isPressed
        let down = pad.dpad.down.isPressed
        let left = pad.dpad.left.isPressed
        let right = pad.dpad.right.isPressed
        let l1 = pad.leftShoulder.isPressed
        let r1 = pad.rightShoulder.isPressed
        let confirm = pad.buttonA.isPressed
        let cancel = pad.buttonB.isPressed

        if up && !prevUp { onMoveSelection?(-1) }
        if down && !prevDown { onMoveSelection?(1) }
        if left && !prevLeft { onAdjustHorizontal?(false) }
        if right && !prevRight { onAdjustHorizontal?(true) }
        if l1 && !prevL1 { onCyclePreset?(false) }
        if r1 && !prevR1 { onCyclePreset?(true) }
        if confirm && !prevConfirm { onConfirm?() }
        if cancel && !prevCancel { onCancel?() }

        prevUp = up
        prevDown = down
        prevLeft = left
        prevRight = right
        prevL1 = l1
        prevR1 = r1
        prevConfirm = confirm
        prevCancel = cancel
    }

    private func activeExtendedGamepad() -> GCExtendedGamepad? {
        var best: GCExtendedGamepad? = nil
        for controller in GCController.controllers() {
            if let ext = controller.extendedGamepad {
                if best == nil || ext.lastEventTimestamp > (best?.lastEventTimestamp ?? 0) {
                    best = ext
                }
            }
        }
        return best
    }

    private func resetPadState() {
        comboHoldTicks = 0
        comboTriggeredThisHold = false
        prevUp = false
        prevDown = false
        prevLeft = false
        prevRight = false
        prevL1 = false
        prevR1 = false
        prevConfirm = false
        prevCancel = false
    }
}
