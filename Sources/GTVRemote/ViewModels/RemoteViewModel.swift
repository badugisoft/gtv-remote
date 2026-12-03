import SwiftUI
import Combine

@MainActor
public final class RemoteViewModel: ObservableObject {
    @Published public var connectionState: ConnectionState = .disconnected
    @Published public var discoveredDevices: [DiscoveredDevice] = []
    @Published public var selectedDevice: DiscoveredDevice? = nil
    
    // Smart text input states
    @Published public var isIMEActive: Bool = false
    @Published public var inputText: String = ""
    @Published public var lastSentKey: RemoteKey? = nil
    @Published public var keyFeedbackAnimation: Bool = false
    @Published public var activePressedKey: RemoteKey? = nil
    private var keyResetWorkItem: DispatchWorkItem?
    @Published public var showDeviceList: Bool = false
    
    // Pairing PIN modal states
    @Published public var isPairingSheetPresented: Bool = false
    @Published public var pairingPrompt: String = ""
    @Published public var pairingPinCode: String = ""
    @Published public var isSearchingDevices: Bool = false
    
    private let discoveryService = DeviceDiscoveryService()
    private let connectionManager = TVConnectionManager.shared
    private var cancellables = Set<AnyCancellable>()
    private var pendingDiscoveredDevice: DiscoveredDevice?
    
    public init() {
        bindServices()
        startDiscovery()
        attemptAutoReconnect()
    }
    
    private func bindServices() {
        discoveryService.$discoveredDevices
            .receive(on: DispatchQueue.main)
            .sink { [weak self] devices in
                guard let self = self else { return }
                self.discoveredDevices = devices
                
                let lastHost = UserDefaults.standard.string(forKey: "gtv_last_host") ?? ""
                let lastName = UserDefaults.standard.string(forKey: "gtv_last_name") ?? ""
                
                // Match discovered device against last paired name or host
                if let matchedDevice = devices.first(where: {
                    (!lastName.isEmpty && ($0.name == lastName || $0.id == lastName)) ||
                    (!lastHost.isEmpty && ($0.host == lastHost || $0.id == lastHost))
                }) {
                    switch self.connectionState {
                    case .connected, .connecting:
                        // An attempt is already in flight or connected; remember the live endpoint as a fallback.
                        if self.pendingDiscoveredDevice?.id != matchedDevice.id {
                            DebugLogger.shared.log("Connection", "Bonjour matched '\(matchedDevice.name)' while \(String(describing: self.connectionState)); skipping duplicate connect (kept as fallback)")
                        }
                        self.pendingDiscoveredDevice = matchedDevice
                    case .pairingRequired:
                        break // never interrupt an active pairing session
                    default:
                        DebugLogger.shared.log("Connection", "Bonjour matched '\(matchedDevice.name)' while \(String(describing: self.connectionState))")
                        if self.selectedDevice == nil || self.selectedDevice?.endpoint == nil || self.selectedDevice?.id == matchedDevice.id {
                            print("[RemoteViewModel] Discovered matched device '\(matchedDevice.name)'. Connecting via live endpoint...")
                            self.pendingDiscoveredDevice = nil
                            self.selectedDevice = matchedDevice
                            self.connectionState = .connecting
                            if !self.connectionManager.connect(to: matchedDevice) {
                                // Manager already has a session in flight; keep live endpoint as fallback if it fails.
                                self.pendingDiscoveredDevice = matchedDevice
                            }
                        }
                    }
                }
            }
            .store(in: &cancellables)
        
        discoveryService.$isSearching
            .receive(on: DispatchQueue.main)
            .assign(to: &$isSearchingDevices)
        
        connectionManager.$state
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                guard let self = self else { return }
                switch state {
                case .disconnected:
                    self.connectionState = .disconnected
                case .connecting:
                    self.connectionState = .connecting
                case .pairing(let prompt):
                    self.pairingPrompt = prompt
                    self.isPairingSheetPresented = true
                    self.connectionState = .pairingRequired(codePrompt: prompt)
                case .connected(let name):
                    self.isPairingSheetPresented = false
                    self.pendingDiscoveredDevice = nil
                    self.connectionState = .connected(deviceName: name)
                case .failed(let error):
                    self.isPairingSheetPresented = false
                    self.connectionState = .error(error)
                    if let fallback = self.pendingDiscoveredDevice {
                        self.pendingDiscoveredDevice = nil
                        DebugLogger.shared.log("Connection", "Connection failed (\(error)); retrying via Bonjour-discovered '\(fallback.name)'")
                        self.connect(to: fallback)
                    }
                }
            }
            .store(in: &cancellables)
        
        connectionManager.$isIMEActive
            .receive(on: DispatchQueue.main)
            .assign(to: &$isIMEActive)
    }
    
    public func startDiscovery() {
        discoveryService.startDiscovery()
    }
    
    /// Attempts instant auto-reconnect to the last paired device on launch.
    /// Connects directly using the persisted host without waiting for Bonjour discovery.
    private func attemptAutoReconnect() {
        guard let lastHost = UserDefaults.standard.string(forKey: "gtv_last_host"),
              !lastHost.isEmpty else { return }
        let lastName = UserDefaults.standard.string(forKey: "gtv_last_name") ?? lastHost
        let device = DiscoveredDevice(id: lastName, name: lastName, host: lastHost, port: 6466, endpoint: nil)
        print("[RemoteViewModel] Auto-reconnecting to saved device: \(lastName) (\(lastHost))")
        selectedDevice = device
        connectionState = .connecting
        connectionManager.connect(to: device)
    }

    public func addManualDevice(host: String) {
        discoveryService.addManualDevice(host: host)
    }
    
    public func connect(to device: DiscoveredDevice) {
        selectedDevice = device
        connectionState = .connecting
        connectionManager.connect(to: device)
    }
    
    public func disconnect() {
        selectedDevice = nil
        pendingDiscoveredDevice = nil
        connectionManager.disconnect()
    }
    
    public func resetPairing() {
        selectedDevice = nil
        pendingDiscoveredDevice = nil
        connectionManager.resetAllPairing()
    }

    public func cancelPairing() {
        isPairingSheetPresented = false
        pairingPinCode = ""
        connectionManager.disconnect()
    }
    
    public func submitPinCode() {
        connectionManager.submitSecretCode(pairingPinCode)
        pairingPinCode = ""
    }
    
    public func sendKey(_ key: RemoteKey) {
        lastSentKey = key
        keyFeedbackAnimation.toggle()

        // Visual feedback: show key in active pressed state for 0.15s
        keyResetWorkItem?.cancel()
        activePressedKey = key
        let item = DispatchWorkItem { [weak self] in
            if self?.activePressedKey == key {
                self?.activePressedKey = nil
            }
        }
        keyResetWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: item)

        connectionManager.sendKey(key)
        print("[Remote Action] Key sent: \(key.rawValue) (\(key.label))")
    }

    public func sendKeyDown(_ key: RemoteKey) {
        lastSentKey = key
        connectionManager.sendKeyDown(key)
        print("[Remote Action] Key down: \(key.rawValue) (\(key.label))")
    }

    public func sendKeyUp(_ key: RemoteKey) {
        connectionManager.sendKeyUp(key)
        print("[Remote Action] Key up: \(key.rawValue) (\(key.label))")
    }

    public func sendKeyLongPress(_ key: RemoteKey, duration: TimeInterval = 1.0) {
        lastSentKey = key
        keyFeedbackAnimation.toggle()
        connectionManager.sendKeyLongPress(key, duration: duration)
        print("[Remote Action] Key long-press: \(key.rawValue) (\(key.label)) [\(duration)s]")
    }
    
    public func sendText(_ text: String) {
        guard !text.isEmpty else { return }
        connectionManager.sendText(text)
        print("[Remote Action] Text sent: \(text)")
        inputText = ""
    }
    
    public func sendClipboardText() {
        if let pasteboard = NSPasteboard.general.string(forType: .string), !pasteboard.isEmpty {
            sendText(pasteboard)
        }
    }
    
    public func launchApp(name: String, uri: String) {
        connectionManager.launchApp(uri: uri)
        print("[Remote Action] Launching app: \(name) (\(uri))")
    }
}
