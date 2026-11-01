import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    var window: UIWindow?
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let window = UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = Controller(); window.makeKeyAndVisible(); self.window = window
        return true
    }
}

final class Controller: UIViewController {
    private let transport = Transport()
    private let live = UISwitch()
    private let host = UITextField()
    private let port = UITextField()
    private let status = UILabel()
    private let movement = UISlider()
    private let zoomSpeed = UISlider()
    private let movementLabel = UILabel()
    private let zoomLabel = UILabel()
    private let joystick = Joystick()
    private var controls: [UIControl] = []
    private var presetButtons: [UIButton] = []
    private let panels = UIStackView()
    private var names = UserDefaults.standard.stringArray(forKey: "presetNames") ?? Array(repeating: "", count: 6)
    private var pulse: Timer?
    private var held: (() -> Void)?
    private var generation = 0
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.10, alpha: 1)
        if names.count != 6 { names = Array(repeating: "", count: 6) }
        let scroll = UIScrollView(); scroll.translatesAutoresizingMaskIntoConstraints = false; view.addSubview(scroll)
        let content = UIStackView(); content.axis = .vertical; content.spacing = 22; content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor), scroll.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 28), content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -28),
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 28), content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -28),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -56)
        ])
        let title = label("PTZ Local", size: 36); title.font = .boldSystemFont(ofSize: 36)
        content.addArrangedSubview(title)
        content.addArrangedSubview(label("Sony SRG-300SE · Direct iPad control", size: 16))
        let connection = row([label("Live control", size: 20), live]); content.addArrangedSubview(connection)
        host.placeholder = "Camera IP · e.g. 192.168.1.100"; host.text = UserDefaults.standard.string(forKey: "cameraHost")
        host.keyboardType = .decimalPad; host.autocorrectionType = .no
        port.placeholder = "UDP port"; port.text = UserDefaults.standard.string(forKey: "cameraPort") ?? "52381"; port.keyboardType = .numberPad
        for field in [host, port] { field.borderStyle = .roundedRect; field.heightAnchor.constraint(equalToConstant: 46).isActive = true }
        port.widthAnchor.constraint(equalToConstant: 110).isActive = true
        content.addArrangedSubview(row([host, port]))
        live.addTarget(self, action: #selector(toggleLive), for: .valueChanged)
        panels.axis = .horizontal; panels.spacing = 28; panels.distribution = .fillEqually
        let left = column(); let right = column(); panels.addArrangedSubview(left); panels.addArrangedSubview(right); content.addArrangedSubview(panels)
        left.addArrangedSubview(label("Pan / tilt", size: 22))
        joystick.heightAnchor.constraint(equalToConstant: 280).isActive = true
        left.addArrangedSubview(joystick)
        joystick.change = { [weak self] x, y, amount in
            guard let self = self else { return }
            if amount < 0.12 { self.releaseMotion(); return }
            self.hold { [weak self] in
                guard let self = self else { return }
                let speed = max(1, Int((Double(self.movement.value) * amount).rounded()))
                self.transport.motion(VISCA.move(x: x, y: y, speed: speed), zoom: false)
            }
        }
        joystick.release = { [weak self] in self?.releaseMotion() }
        movement.minimumValue = 1; movement.maximumValue = 24; movement.value = 3
        zoomSpeed.minimumValue = 0; zoomSpeed.maximumValue = 7; zoomSpeed.value = 3
        for slider in [movement, zoomSpeed] { slider.addTarget(self, action: #selector(speedChanged), for: .valueChanged) }
        left.addArrangedSubview(movementLabel); left.addArrangedSubview(movement)
        right.addArrangedSubview(label("Zoom", size: 22))
        let wide = button("Hold Wide"); let tele = button("Hold Tele")
        wide.tag = -1; tele.tag = 1
        for control in [wide, tele] {
            control.isExclusiveTouch = true
            control.addTarget(self, action: #selector(zoomDown(_:)), for: .touchDown)
            control.addTarget(self, action: #selector(zoomUp), for: [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit])
            controls.append(control)
        }
        right.addArrangedSubview(row([wide, tele])); right.addArrangedSubview(zoomLabel); right.addArrangedSubview(zoomSpeed)
        let stop = button("STOP ALL"); stop.backgroundColor = .systemRed
        stop.addTarget(self, action: #selector(stopAll), for: .touchDown); right.addArrangedSubview(stop)
        right.addArrangedSubview(label("Presets", size: 22))
        for index in 0..<6 {
            let recall = button(names[index].isEmpty ? "Preset \(index + 1)" : names[index]); recall.tag = index
            recall.addTarget(self, action: #selector(recallPreset(_:)), for: .touchUpInside)
            let edit = button("⋯"); edit.tag = index; edit.widthAnchor.constraint(equalToConstant: 54).isActive = true
            edit.accessibilityLabel = "Edit preset \(index + 1)"
            edit.addTarget(self, action: #selector(editPreset(_:)), for: .touchUpInside)
            controls.append(recall); presetButtons.append(recall)
            right.addArrangedSubview(row([recall, edit]))
        }
        status.numberOfLines = 0; status.text = "Live OFF · camera commands blocked"; status.accessibilityTraits = .updatesFrequently
        content.addArrangedSubview(status)
        content.addArrangedSubview(label("Control only · no Mac required · no live video", size: 14))
        transport.report = { [weak self] text in self?.status.text = text }
        speedChanged(); setEnabled(false)
        NotificationCenter.default.addObserver(self, selector: #selector(resignActive), name: UIApplication.willResignActiveNotification, object: nil)
        pulse = Timer(timeInterval: 0.18, repeats: true) { [weak self] _ in self?.held?() }
        RunLoop.main.add(pulse!, forMode: .common)
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        panels.axis = view.bounds.width < 650 ? .vertical : .horizontal
    }
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        stopAll(); super.viewWillTransition(to: size, with: coordinator)
    }
    deinit { pulse?.invalidate(); NotificationCenter.default.removeObserver(self) }
    private func label(_ text: String, size: CGFloat) -> UILabel { let l = UILabel(); l.text = text; l.font = .systemFont(ofSize: size); l.numberOfLines = 0; return l }
    private func column() -> UIStackView { let s = UIStackView(); s.axis = .vertical; s.spacing = 14; return s }
    private func row(_ views: [UIView]) -> UIStackView { let s = UIStackView(arrangedSubviews: views); s.spacing = 12; s.alignment = .center; return s }
    private func button(_ title: String) -> UIButton {
        let b = UIButton(type: .system); b.setTitle(title, for: .normal); b.titleLabel?.font = .boldSystemFont(ofSize: 17)
        b.setTitleColor(.white, for: .normal); b.backgroundColor = UIColor(white: 0.16, alpha: 1); b.layer.cornerRadius = 12
        b.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true; return b
    }
    private func setEnabled(_ value: Bool) {
        joystick.isUserInteractionEnabled = value; joystick.alpha = value ? 1 : 0.4
        controls.forEach { $0.isEnabled = value; $0.alpha = value ? 1 : 0.4 }
        host.isEnabled = !value; port.isEnabled = !value
    }
    @objc private func speedChanged() {
        movement.value = movement.value.rounded(); zoomSpeed.value = zoomSpeed.value.rounded()
        movementLabel.text = "Movement speed · \(Int(movement.value)) / 24"
        zoomLabel.text = "Zoom speed · \(Int(zoomSpeed.value)) / 7"
    }
    @objc private func toggleLive() {
        generation += 1; let token = generation
        held = nil; joystick.reset()
        if !live.isOn {
            setEnabled(false); transport.disable(); status.text = "Live OFF · camera commands blocked"; return
        }
        let address = (host.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard VISCA.validHost(address), let number = UInt16(port.text ?? ""), number > 0 else {
            live.isOn = false; status.text = "Enter a private IPv4 camera address and UDP port 1–65535."; return
        }
        view.endEditing(true); live.isEnabled = false; host.isEnabled = false; port.isEnabled = false
        UserDefaults.standard.set(address, forKey: "cameraHost"); UserDefaults.standard.set(String(number), forKey: "cameraPort")
        transport.enable(host: address, port: number) { [weak self] ok in
            guard let self = self, token == self.generation else { return }
            self.live.isEnabled = true; self.live.isOn = ok; self.setEnabled(ok)
        }
    }
    private func hold(_ action: @escaping () -> Void) { guard live.isOn, live.isEnabled else { return }; held = action; action() }
    private func releaseMotion() { held = nil; transport.stop() }
    @objc private func zoomDown(_ button: UIButton) {
        joystick.reset()
        hold { [weak self] in guard let self = self else { return }; self.transport.motion(VISCA.zoom(direction: button.tag, speed: Int(self.zoomSpeed.value)), zoom: true) }
    }
    @objc private func zoomUp() { releaseMotion() }
    @objc private func stopAll() { held = nil; joystick.reset(); transport.stop() }
    @objc private func resignActive() {
        generation += 1; held = nil; joystick.reset(); live.isOn = false; live.isEnabled = true; setEnabled(false)
        status.text = "Live OFF · re-enable after returning to the app"
        if backgroundTask == .invalid {
            backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "PTZ final stops") { [weak self] in self?.endBackgroundTask() }
        }
        transport.disable { [weak self] in self?.endBackgroundTask() }
    }
    private func endBackgroundTask() {
        if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask); backgroundTask = .invalid }
    }
    @objc private func recallPreset(_ button: UIButton) {
        guard live.isOn else { return }; held = nil; joystick.reset(); transport.preset(button.tag, save: false)
    }
    @objc private func editPreset(_ button: UIButton) {
        stopAll()
        let index = button.tag
        let alert = UIAlertController(title: "Preset \(index + 1)", message: "Rename its label or save the camera’s current position.", preferredStyle: .alert)
        alert.addTextField { $0.text = self.names[index]; $0.placeholder = "Preset name (up to 40 characters)" }
        alert.addAction(UIAlertAction(title: "Rename", style: .default) { _ in
            let text = String((alert.textFields?.first?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
            self.names[index] = text; UserDefaults.standard.set(self.names, forKey: "presetNames")
            self.presetButtons[index].setTitle(text.isEmpty ? "Preset \(index + 1)" : text, for: .normal)
        })
        if live.isOn {
            alert.addAction(UIAlertAction(title: "Save camera position…", style: .default) { _ in
                let confirm = UIAlertController(title: "Overwrite preset \(index + 1)?", message: "This replaces the position stored in the camera.", preferredStyle: .alert)
                confirm.addAction(UIAlertAction(title: "Cancel", style: .cancel))
                confirm.addAction(UIAlertAction(title: "Overwrite", style: .destructive) { _ in if self.live.isOn { self.transport.preset(index, save: true) } })
                self.present(confirm, animated: true)
            })
        }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel)); present(alert, animated: true)
    }
}

final class Joystick: UIView {
    var change: ((Int, Int, Double) -> Void)?
    var release: (() -> Void)?
    private var active: UITouch?
    private var offset = CGPoint.zero
    override init(frame: CGRect) { super.init(frame: frame); isMultipleTouchEnabled = false; isExclusiveTouch = true; backgroundColor = .clear; accessibilityLabel = "Pan tilt joystick. Drag to move; release to stop." }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func reset() { active = nil; offset = .zero; setNeedsDisplay() }
    override func draw(_ rect: CGRect) {
        let center = CGPoint(x: bounds.midX, y: bounds.midY); let radius = min(bounds.width, bounds.height) / 2 - 14
        UIColor(white: 0.12, alpha: 1).setFill(); UIBezierPath(ovalIn: CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)).fill()
        UIColor(white: 0.3, alpha: 1).setStroke()
        let lines = UIBezierPath(); lines.move(to: CGPoint(x: center.x-radius, y: center.y)); lines.addLine(to: CGPoint(x: center.x+radius, y: center.y)); lines.move(to: CGPoint(x: center.x, y: center.y-radius)); lines.addLine(to: CGPoint(x: center.x, y: center.y+radius)); lines.stroke()
        UIColor.systemGreen.setFill(); UIBezierPath(ovalIn: CGRect(x: center.x+offset.x-24, y: center.y+offset.y-24, width: 48, height: 48)).fill()
    }
    private func update(_ touch: UITouch) {
        let p = touch.location(in: self); let radius = max(1, min(bounds.width, bounds.height)/2 - 38)
        let dx = p.x-bounds.midX, dy = p.y-bounds.midY; let length = hypot(dx, dy); let scale = length > radius ? radius/length : 1
        offset = CGPoint(x: dx*scale, y: dy*scale); setNeedsDisplay()
        let amount = min(1, Double(length/radius))
        change?(abs(dx) < length*0.35 ? 0 : dx < 0 ? -1 : 1, abs(dy) < length*0.35 ? 0 : dy < 0 ? -1 : 1, amount)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { guard active == nil, let t = touches.first else { return }; active = t; update(t) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { if let t = active, touches.contains(t) { update(t) } }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { if let t = active, touches.contains(t) { reset(); release?() } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { reset(); release?() }
}
