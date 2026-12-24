import CoreBluetooth

/// Liaison BLE avec l'enceinte. Tout se passe sur le fil principal.
final class Speaker: NSObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    typealias Done = (Result<Any, Failure>) -> Void
    var onData: (Data) -> Void = { _ in }, onDrop: () -> Void = {}
    private var central: CBCentralManager?
    private var peripheral: CBPeripheral?, writer: CBCharacteristic?
    private var ready: [(Failure?) -> Void] = [], scanDone: Done?, linkDone: Done?, writes: [Done] = []
    private var best: (CBPeripheral, Int)?, scanID = 0, linked = false

    var known: [String: String]? {
        guard let id = UserDefaults.standard.string(forKey: "speaker") else { return nil }
        return ["id": id, "name": UserDefaults.standard.string(forKey: "speakerName") ?? "EDIFIER BLE"]
    }

    // Le système n'est prêt qu'un instant après le premier appel (et l'autorisation).
    private func whenReady(_ f: @escaping (Failure?) -> Void) {
        ready.append(f)
        if central == nil { central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false]) } else { flush() }
    }
    private func flush() {
        guard let c = central else { return }
        let problem: Failure?
        switch c.state {
        case .poweredOn: problem = nil
        case .unauthorized: problem = Failure("NotAllowedError", "Bluetooth refusé")
        case .poweredOff, .unsupported: problem = Failure("NotFoundError", "Bluetooth adapter not available")
        default: return
        }
        let all = ready; ready = []; all.forEach { $0(problem) }
    }
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        if c.state != .poweredOn { dropped(); finishScan() }
        flush()
    }

    func scan(_ done: @escaping Done) {
        whenReady { [self] problem in
            if let problem { return done(.failure(problem)) }
            finishScan(); disconnect()
            scanDone = done; best = nil; scanID += 1; let id = scanID
            central?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in if self?.scanID == id { self?.finishScan() } }
        }
    }
    private func finishScan() {
        guard let done = scanDone else { return }
        scanDone = nil; scanID += 1; central?.stopScan()
        guard let (p, _) = best else { return done(.failure(Failure("NotFoundError", "aucune enceinte trouvée"))) }
        peripheral = p
        UserDefaults.standard.set(p.identifier.uuidString, forKey: "speaker"); UserDefaults.standard.set(p.name ?? "EDIFIER BLE", forKey: "speakerName")
        done(.success(known!))
    }
    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData ad: [String: Any], rssi: NSNumber) {
        guard scanDone != nil else { return }
        let name = (ad[CBAdvertisementDataLocalNameKey] as? String ?? p.name ?? "").uppercased()
        let ids = ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        guard name.hasPrefix("EDIFIER") || ids.contains(CBUUID(string: "D300")) else { return }
        let first = best == nil, level = rssi.intValue > 0 ? -127 : rssi.intValue
        if first || level > best!.1 { best = (p, level) }
        // Une seconde de plus pour garder la plus proche s'il y en a plusieurs.
        if first { let id = scanID; DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in if self?.scanID == id { self?.finishScan() } } }
    }

    func connect(_ done: @escaping Done) {
        whenReady { [self] problem in
            if let problem { return done(.failure(problem)) }
            if peripheral == nil, let id = UserDefaults.standard.string(forKey: "speaker").flatMap(UUID.init) { peripheral = central?.retrievePeripherals(withIdentifiers: [id]).first }
            guard let p = peripheral else { return done(.failure(Failure("NetworkError", "enceinte inconnue"))) }
            linkDone?(.failure(Failure("AbortError", "remplacé"))); linkDone = done; writer = nil; linked = false
            p.delegate = self
            central?.connect(p)
        }
    }
    func disconnect() {
        if let p = peripheral, p.state != .disconnected { central?.cancelPeripheralConnection(p) }
        linked = false; settle(Failure("NetworkError", "liaison fermée"))
    }
    private func settle(_ f: Failure) {
        let l = linkDone, w = writes; linkDone = nil; writes = []; writer = nil
        l?(.failure(f)); w.forEach { $0(.failure(f)) }
    }
    private func dropped() { let was = linked; linked = false; settle(Failure("NetworkError", "liaison coupée")); if was { onDrop() } }
    private func refuse(_ t: String) { let l = linkDone; linkDone = nil; if let p = peripheral { central?.cancelPeripheralConnection(p) }; l?(.failure(Failure("NotSupportedError", t))) }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) { if linkDone == nil { c.cancelPeripheralConnection(p) } else { p.discoverServices(nil) } }
    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) { if p === peripheral { dropped() } }
    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        // Une coupure tardive ne doit pas annuler une nouvelle connexion en cours.
        if p === peripheral, linked || writer != nil || error != nil { dropped() }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        // 4809xxxx-1a48-11e9-ab14-d663bd873d93, xxxx selon la révision
        guard let s = p.services?.first(where: { let u = $0.uuid.uuidString.uppercased(); return u.hasPrefix("4809") && u.hasSuffix("-1A48-11E9-AB14-D663BD873D93") }) else { return refuse("cet appareil n'a pas le service de contrôle de la R990BT") }
        p.discoverCharacteristics(nil, for: s)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        let find = { (id: String) in s.characteristics?.first { $0.uuid.uuidString.uppercased().hasPrefix(id) } }
        guard let n = find("48090001"), let w = find("48090002") else { return refuse("commandes introuvables sur cet appareil") }
        writer = w; p.setNotifyValue(true, for: n)
    }
    func peripheral(_ p: CBPeripheral, didUpdateNotificationStateFor c: CBCharacteristic, error: Error?) {
        if let error { return refuse(error.localizedDescription) }
        guard c.isNotifying, let l = linkDone else { return }
        linkDone = nil; linked = true; l(.success(true))
    }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) { if let d = c.value, linked { onData(d) } }

    func write(_ d: Data, _ done: @escaping Done) {
        guard linked, let p = peripheral, let w = writer else { return done(.failure(Failure("NetworkError", "non connectée"))) }
        if w.properties.contains(.write) { writes.append(done); p.writeValue(d, for: w, type: .withResponse) }
        else { p.writeValue(d, for: w, type: .withoutResponse); done(.success(true)) }
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor c: CBCharacteristic, error: Error?) {
        guard !writes.isEmpty else { return }
        writes.removeFirst()(error.map { .failure(Failure("NetworkError", $0.localizedDescription)) } ?? .success(true))
    }
}
