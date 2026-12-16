import AppKit
import Carbon

// Reserve Redo only while there is an actual correction to undo.
final class UndoShortcut {
    private var handler: EventHandlerRef?
    private var key: EventHotKeyRef?
    weak var owner: FlipApp?
    static let id = EventHotKeyID(signature:0x464C4950,id:1)
    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{ _,event,context in
            guard let context, let event else {return OSStatus(eventNotHandledErr)}
            var received = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                    nil,MemoryLayout<EventHotKeyID>.size,nil,&received) == noErr,
                  received.signature == UndoShortcut.id.signature, received.id == UndoShortcut.id.id
                  else { return OSStatus(eventNotHandledErr) }
            Unmanaged<UndoShortcut>.fromOpaque(context).takeUnretainedValue().owner?.undoWord()
            return noErr
        },1,&spec,Unmanaged.passUnretained(self).toOpaque(),&handler)
    }
    func update(_ enabled:Bool) {
        if enabled, handler != nil, key == nil {
            RegisterEventHotKey(UInt32(kVK_ANSI_Z),UInt32(cmdKey | shiftKey),Self.id,
                                GetApplicationEventTarget(),0,&key)
        } else if !enabled, let key {
            UnregisterEventHotKey(key)
            self.key = nil
        }
    }
    deinit {
        update(false)
        if let handler { RemoveEventHandler(handler) }
    }
}

extension FlipApp {
    @objc func undoWord() {
        guard monitor != nil, let edit = undo else {return}
        clearEditState()
        let generation = revision
        // Ignore the menu click itself, but cancel if typing resumes.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.055) { [weak self] in
            guard let self, self.monitor != nil, self.revision == generation,
                  AXIsProcessTrusted(), !IsSecureEventInputEnabled() else {return}
            _ = self.follow(edit,edit.pid,currentLayout(),restore:true,idle:{
                self.revision == generation &&
                CGEventSource.secondsSinceLastEventType(.combinedSessionState,eventType:.keyDown) >= 0.045
            },current:currentLayout,switchTo:{_ = TISSelectInputSource($0)})
        }
    }
}
