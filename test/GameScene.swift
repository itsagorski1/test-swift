//
//  GameScene.swift
//  test
//
//  Created by Jonah Gorski on 6/15/26.
//

import SpriteKit
import GameplayKit
import AppKit
import ImageIO

extension SKColor {
    convenience init(hex: Int, alpha: CGFloat = 1.0) {
        let r = CGFloat((hex & 0xFF0000) >> 16) / 255.0
        let g = CGFloat((hex & 0x00FF00) >> 8) / 255.0
        let b = CGFloat(hex & 0x0000FF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}

enum ComponentType: String {
    case networker
    case computer
    case printerScannerCopier
    case screen

    var buttonTitle: String {
        switch self {
        case .networker: return "Networker"
        case .computer: return "Computer"
        case .printerScannerCopier: return "Printer"
        case .screen: return "Screen"
        }
    }

    var title: String {
        switch self {
        case .networker: return "Networker"
        case .computer: return "Computer"
        case .printerScannerCopier: return "Printer/Scanner/Copier"
        case .screen: return "Screen"
        }
    }

    var subtitle: String {
        switch self {
        case .networker: return "Routes packets"
        case .computer: return "macOS Tahoe, latest software, best M-chip"
        case .printerScannerCopier: return "Prints, scans, copies"
        case .screen: return "Controlled by a computer"
        }
    }

    var size: CGSize {
        switch self {
        case .networker: return CGSize(width: 192, height: 128)
        case .computer: return CGSize(width: 256, height: 128)
        case .printerScannerCopier: return CGSize(width: 256, height: 128)
        case .screen: return CGSize(width: 192, height: 128)
        }
    }

    var fillColor: SKColor {
        switch self {
        case .networker: return SKColor(hex: 0x14315C)
        case .computer: return SKColor(hex: 0x263447)
        case .printerScannerCopier: return SKColor(hex: 0x3E342A)
        case .screen: return SKColor(hex: 0x16251D)
        }
    }

    var strokeColor: SKColor {
        switch self {
        case .networker: return SKColor(hex: 0x4CC9F0)
        case .computer: return SKColor(hex: 0xA8DADC)
        case .printerScannerCopier: return SKColor(hex: 0xF2CC8F)
        case .screen: return SKColor(hex: 0x95D5B2)
        }
    }

    var maxConnections: Int {
        portDefinitions.count
    }

    var portDefinitions: [ComponentPort] {
        switch self {
        case .networker:
            return [
                ComponentPort(id: "network-1", kind: .network, title: "NET"),
                ComponentPort(id: "network-2", kind: .network, title: "NET"),
                ComponentPort(id: "network-3", kind: .network, title: "NET"),
                ComponentPort(id: "network-4", kind: .network, title: "NET")
            ]
        case .computer:
            return [
                ComponentPort(id: "screen-1", kind: .display, title: "SCR"),
                ComponentPort(id: "network-1", kind: .network, title: "NET"),
                ComponentPort(id: "printer-1", kind: .peripheral, title: "PRN"),
                ComponentPort(id: "printer-2", kind: .peripheral, title: "PRN")
            ]
        case .printerScannerCopier:
            return [
                ComponentPort(id: "network-1", kind: .network, title: "NET"),
                ComponentPort(id: "computer-1", kind: .peripheral, title: "CPU"),
                ComponentPort(id: "computer-2", kind: .peripheral, title: "CPU"),
                ComponentPort(id: "printer-1", kind: .printerLink, title: "PRN")
            ]
        case .screen:
            return [
                ComponentPort(id: "screen-1", kind: .display, title: "SCR"),
                ComponentPort(id: "screen-2", kind: .display, title: "SCR"),
                ComponentPort(id: "screen-3", kind: .display, title: "SCR"),
                ComponentPort(id: "screen-4", kind: .display, title: "SCR")
            ]
        }
    }
}

enum PortKind: String {
    case network
    case display
    case peripheral
    case printerLink

    func canConnect(to other: PortKind) -> Bool {
        self == other
    }
}

struct ComponentPort {
    let id: String
    let kind: PortKind
    let title: String
}

struct WireConnection {
    let from: SKShapeNode
    let fromPortID: String
    let to: SKShapeNode
    let toPortID: String
    let node: SKShapeNode
}

struct PendingWireSelection {
    let component: SKShapeNode
    let portID: String
}

class GameScene: SKScene, NSTextFieldDelegate {
    
    var entities = [GKEntity]()
    var graphs = [String : GKGraph]()
    
    private var lastUpdateTime : TimeInterval = 0
    private var label : SKLabelNode?
    private var lineNode : SKShapeNode?
    private let gridSize: CGFloat = 32
    private var wires = [WireConnection]()
    private var pendingWireStart: PendingWireSelection? = nil
    private var nextComponentID = 1
    private var connectedScreenTextures: [SKTexture]? = nil
    private var isLoadingConnectedScreenGIF = false
    private var connectedScreenGIFLoadFailed = false
    private let connectedScreenGIFURL = URL(string: "https://i.pinimg.com/originals/89/5c/e7/895ce751ba0379700381d17a67086931.gif")!
    private var hasShownRickroll = false
    
    var selectedComponentType: ComponentType = .networker
    
    // --- SELECTION & DRAG TRACKING VARIABLES ---
    private var selectedNode: SKShapeNode? = nil
    private var isDragging = false
    
    override func willMove(from view: SKView) {
        button1.removeFromSuperview()
        button2.removeFromSuperview()
        button3.removeFromSuperview()
        networkerButton.removeFromSuperview()
        computerButton.removeFromSuperview()
        printerButton.removeFromSuperview()
        screenButton.removeFromSuperview()
    }
    
    // 1. Force the Mac window to drop focus when you hit Return/Enter
    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            self.view?.window?.makeFirstResponder(self.view)
            return true
        }
        return false
    }
    
    override func sceneDidLoad() {
        self.lastUpdateTime = 0
        
        self.label = self.childNode(withName: "//helloLabel") as? SKLabelNode
        if let label = self.label {
            label.alpha = 0.0
            label.run(SKAction.fadeIn(withDuration: 2.0))
        }
    }

    override func didChangeSize(_ oldSize: CGSize) {
        drawGrid()
        updateAllWires()
    }

    func drawGrid() {
        childNode(withName: "grid")?.removeFromParent()

        let gridNode = SKNode()
        gridNode.name = "grid"
        gridNode.zPosition = -100

        let lineColor = SKColor(white: 0.2, alpha: 0.45)
        var x: CGFloat = 0
        while x <= size.width {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: x, y: 0))
            path.addLine(to: CGPoint(x: x, y: size.height))
            let line = SKShapeNode(path: path)
            line.strokeColor = lineColor
            line.lineWidth = 1
            gridNode.addChild(line)
            x += gridSize
        }

        var y: CGFloat = 0
        while y <= size.height {
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: size.width, y: y))
            let line = SKShapeNode(path: path)
            line.strokeColor = lineColor
            line.lineWidth = 1
            gridNode.addChild(line)
            y += gridSize
        }

        addChild(gridNode)
    }

    func snapToGrid(_ position: CGPoint) -> CGPoint {
        CGPoint(
            x: round(position.x / gridSize) * gridSize,
            y: round(position.y / gridSize) * gridSize
        )
    }

    func snapComponentPosition(_ position: CGPoint, size: CGSize) -> CGPoint {
        CGPoint(
            x: round((position.x - size.width / 2) / gridSize) * gridSize + size.width / 2,
            y: round((position.y - size.height / 2) / gridSize) * gridSize + size.height / 2
        )
    }

    func snapComponentPosition(_ position: CGPoint, for component: SKShapeNode) -> CGPoint {
        guard let type = componentType(for: component) else {
            return snapToGrid(position)
        }
        return snapComponentPosition(position, size: type.size)
    }
    
    // 4. Clean click actions that cleanly fade out individual clones
    func touchDown(atPoint pos : CGPoint) {
        handleWireClick(at: pos)
    }
    
    func touchUp(atPoint pos : CGPoint) {
        // Wires are made with two clicks, so mouse-up does not create anything.
    }
    
    func createComponent(_ type: ComponentType, at position: CGPoint) {
        let component = SKShapeNode(rectOf: type.size, cornerRadius: 8)
        component.name = "clone"
        component.position = snapComponentPosition(position, size: type.size)
        component.lineWidth = 3
        component.fillColor = type.fillColor
        component.strokeColor = type.strokeColor
        component.zPosition = 10
        component.userData = NSMutableDictionary()
        component.userData?["componentType"] = type.rawValue
        component.userData?["componentID"] = nextComponentID
        nextComponentID += 1
        rememberDefaultStroke(for: component)

        let titleLabel = SKLabelNode(text: type.title)
        titleLabel.fontName = "Menlo-Bold"
        titleLabel.fontSize = 15
        titleLabel.fontColor = .white
        titleLabel.verticalAlignmentMode = .center
        titleLabel.horizontalAlignmentMode = .center
        titleLabel.position = CGPoint(x: 0, y: 12)

        let subtitleLabel = SKLabelNode(text: type.subtitle)
        subtitleLabel.fontName = "Menlo"
        subtitleLabel.fontSize = 9
        subtitleLabel.fontColor = SKColor(white: 0.88, alpha: 1)
        subtitleLabel.verticalAlignmentMode = .center
        subtitleLabel.horizontalAlignmentMode = .center
        subtitleLabel.position = CGPoint(x: 0, y: -14)

        let statusLabel = SKLabelNode(text: "offline")
        statusLabel.name = "statusLabel"
        statusLabel.fontName = "Menlo-Bold"
        statusLabel.fontSize = 9
        statusLabel.fontColor = SKColor(hex: 0xE76F51)
        statusLabel.verticalAlignmentMode = .center
        statusLabel.horizontalAlignmentMode = .center
        statusLabel.position = CGPoint(x: 0, y: -type.size.height / 2 + 12)

        if type == .screen {
            let screenFaceSize = CGSize(width: type.size.width - 56, height: 72)
            let screenFace = SKShapeNode(rectOf: screenFaceSize, cornerRadius: 5)
            screenFace.fillColor = SKColor(hex: 0x081C15)
            screenFace.strokeColor = SKColor(hex: 0x95D5B2)
            screenFace.lineWidth = 1.5
            screenFace.position = CGPoint(x: -16, y: 14)
            screenFace.name = "screenFace"

            let screenSprite = SKSpriteNode(color: SKColor.black, size: CGSize(width: screenFaceSize.width - 10, height: screenFaceSize.height - 10))
            screenSprite.name = "screenGif"
            screenSprite.position = CGPoint.zero
            screenSprite.zPosition = 1
            screenSprite.isHidden = true
            screenFace.addChild(screenSprite)

            let screenText = SKLabelNode(text: "No signal")
            screenText.name = "screenText"
            screenText.fontName = "Menlo-Bold"
            screenText.fontSize = 10
            screenText.fontColor = SKColor(hex: 0x95D5B2)
            screenText.verticalAlignmentMode = .center
            screenText.horizontalAlignmentMode = .center
            screenText.position = CGPoint.zero
            screenText.zPosition = 2
            screenFace.addChild(screenText)
            component.addChild(screenFace)

            titleLabel.position = CGPoint(x: -16, y: -38)
            subtitleLabel.isHidden = true
        }

        component.addChild(titleLabel)
        component.addChild(subtitleLabel)
        component.addChild(statusLabel)
        addPorts(to: component, type: type)
        self.addChild(component)
        updateNetworkStatus()
    }

    func addPorts(to component: SKShapeNode, type: ComponentType) {
        for (portDefinition, position) in portPositions(for: type) {
            let portNode = SKShapeNode(circleOfRadius: 6)
            portNode.name = "port:\(portDefinition.id)"
            portNode.position = position
            portNode.zPosition = 40
            portNode.lineWidth = 2
            portNode.fillColor = SKColor.black
            portNode.strokeColor = type.strokeColor
            portNode.userData = NSMutableDictionary()
            portNode.userData?["portID"] = portDefinition.id
            portNode.userData?["portKind"] = portDefinition.kind.rawValue
            component.addChild(portNode)

            let label = SKLabelNode(text: portDefinition.title)
            label.fontName = "Menlo-Bold"
            label.fontSize = 7
            label.fontColor = SKColor(white: 0.85, alpha: 1)
            label.verticalAlignmentMode = .center
            label.horizontalAlignmentMode = .right
            label.position = CGPoint(x: position.x - 12, y: position.y)
            label.zPosition = 41
            component.addChild(label)
        }
    }

    func portPositions(for type: ComponentType) -> [(ComponentPort, CGPoint)] {
        let halfWidth = type.size.width / 2
        let halfHeight = type.size.height / 2
        let ports = type.portDefinitions
        let startY = halfHeight

        return ports.enumerated().map { index, port in
            let y = startY - CGFloat(index) * gridSize
            return (port, CGPoint(x: halfWidth, y: y))
        }
    }

    func rememberDefaultStroke(for node: SKShapeNode) {
        node.userData = node.userData ?? NSMutableDictionary()
        node.userData?["defaultStrokeColor"] = node.strokeColor
    }

    func restoreDefaultStroke(for node: SKShapeNode?) {
        guard let node = node else { return }
        if let defaultColor = node.userData?["defaultStrokeColor"] as? SKColor {
            node.strokeColor = defaultColor
        }
    }

    func selectableShape(from node: SKNode) -> SKShapeNode? {
        var currentNode: SKNode? = node
        while let nodeToCheck = currentNode {
            if let shape = nodeToCheck as? SKShapeNode, shape.name == "clone" {
                return shape
            }
            currentNode = nodeToCheck.parent
        }
        return nil
    }

    func portSelection(from node: SKNode) -> PendingWireSelection? {
        var currentNode: SKNode? = node
        var portID: String? = nil

        while let nodeToCheck = currentNode {
            if portID == nil,
               let name = nodeToCheck.name,
               name.hasPrefix("port:") {
                portID = String(name.dropFirst("port:".count))
            }

            if let shape = nodeToCheck as? SKShapeNode,
               shape.name == "clone",
               let id = portID {
                return PendingWireSelection(component: shape, portID: id)
            }

            currentNode = nodeToCheck.parent
        }

        return nil
    }

    func componentType(for node: SKShapeNode) -> ComponentType? {
        guard let rawValue = node.userData?["componentType"] as? String else { return nil }
        return ComponentType(rawValue: rawValue)
    }

    func componentID(for node: SKShapeNode) -> Int {
        node.userData?["componentID"] as? Int ?? 0
    }

    func handleWireClick(at position: CGPoint) {
        let clickedNodes = nodes(at: position)
        guard let clickedPort = clickedNodes.compactMap({ portSelection(from: $0) }).first,
              componentType(for: clickedPort.component) != nil else {
            clearPendingWireStart()
            return
        }

        if pendingWireStart == nil {
            pendingWireStart = clickedPort
            clickedPort.component.strokeColor = SKColor.yellow
            setPortHighlight(on: clickedPort, highlighted: true)
            return
        }

        guard let start = pendingWireStart else { return }
        if start.component == clickedPort.component && start.portID == clickedPort.portID {
            clearPendingWireStart()
            return
        }

        if canCreateWire(from: start, to: clickedPort) {
            createWire(from: start, to: clickedPort)
        }

        clearPendingWireStart()
    }

    func clearPendingWireStart() {
        guard let pendingWireStart = pendingWireStart else { return }
        restoreDefaultStroke(for: pendingWireStart.component)
        self.pendingWireStart = nil
        updatePortStates()
    }

    func setPortHighlight(on selection: PendingWireSelection, highlighted: Bool) {
        guard let port = selection.component.childNode(withName: "port:\(selection.portID)") as? SKShapeNode else { return }
        port.fillColor = highlighted ? SKColor.yellow : SKColor.black
    }

    func canCreateWire(from first: PendingWireSelection, to second: PendingWireSelection) -> Bool {
        guard let firstType = componentType(for: first.component), let secondType = componentType(for: second.component) else {
            return false
        }

        if first.component == second.component {
            print("Choose ports on two different components.")
            return false
        }

        if isPortUsed(first.portID, on: first.component) || isPortUsed(second.portID, on: second.component) {
            print("That port is already in use.")
            return false
        }

        if wires.contains(where: { ($0.from == first.component && $0.to == second.component) || ($0.from == second.component && $0.to == first.component) }) {
            print("Those components are already wired together.")
            return false
        }

        if connectionCount(for: first.component) >= firstType.maxConnections || connectionCount(for: second.component) >= secondType.maxConnections {
            print("One of those components has no free ports.")
            return false
        }

        if canConnectPorts(first, firstType: firstType, second, secondType: secondType) {
            return true
        }

        print("Those port types do not belong together.")
        return false
    }

    func canConnectPorts(_ first: PendingWireSelection, firstType: ComponentType, _ second: PendingWireSelection, secondType: ComponentType) -> Bool {
        guard let firstKind = portKind(first.portID, on: firstType),
              let secondKind = portKind(second.portID, on: secondType),
              firstKind.canConnect(to: secondKind) else {
            return false
        }

        switch firstKind {
        case .network:
            return firstType == .networker || secondType == .networker
        case .display:
            return [firstType, secondType].contains(.computer) && [firstType, secondType].contains(.screen)
        case .peripheral:
            return [firstType, secondType].contains(.computer) && [firstType, secondType].contains(.printerScannerCopier)
        case .printerLink:
            return firstType == .printerScannerCopier && secondType == .printerScannerCopier
        }
    }

    func portKind(_ portID: String, on type: ComponentType) -> PortKind? {
        type.portDefinitions.first(where: { $0.id == portID })?.kind
    }

    func isPortUsed(_ portID: String, on component: SKShapeNode) -> Bool {
        wires.contains { wire in
            (wire.from == component && wire.fromPortID == portID) ||
            (wire.to == component && wire.toPortID == portID)
        }
    }

    func connectionCount(for component: SKShapeNode) -> Int {
        wires.filter { $0.from == component || $0.to == component }.count
    }

    func createWire(from first: PendingWireSelection, to second: PendingWireSelection) {
        let wire = SKShapeNode()
        wire.name = "wire"
        wire.zPosition = 1
        wire.strokeColor = SKColor(hex: 0x2A9D8F)
        wire.lineWidth = 4
        wire.lineCap = .round
        addChild(wire)

        let connection = WireConnection(
            from: first.component,
            fromPortID: first.portID,
            to: second.component,
            toPortID: second.portID,
            node: wire
        )
        wires.append(connection)
        updateWire(connection)
        updateNetworkStatus()
        updatePortStates()
        showRickrollIfNeeded(for: connection)
    }

    func showRickrollIfNeeded(for connection: WireConnection) {
        guard isScreenComputerConnection(connection) else { return }
        showRickroll()
    }

    func isScreenComputerConnection(_ connection: WireConnection) -> Bool {
        let fromType = componentType(for: connection.from)
        let toType = componentType(for: connection.to)
        return (fromType == .screen && toType == .computer) ||
            (fromType == .computer && toType == .screen)
    }

    func updateWire(_ connection: WireConnection) {
        let path = CGMutablePath()
        let points = shortestGridWirePath(for: connection)
        guard let firstPoint = points.first else { return }
        path.move(to: firstPoint)
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        connection.node.path = path
    }

    func shortestGridWirePath(for connection: WireConnection) -> [CGPoint] {
        let start = portWorldPosition(connection.fromPortID, on: connection.from)
        let end = portWorldPosition(connection.toPortID, on: connection.to)
        let horizontalFirst = [
            start,
            CGPoint(x: end.x, y: start.y),
            end
        ]
        let verticalFirst = [
            start,
            CGPoint(x: start.x, y: end.y),
            end
        ]

        return pathLength(horizontalFirst) <= pathLength(verticalFirst) ? horizontalFirst : verticalFirst
    }

    func portWorldPosition(_ portID: String, on component: SKShapeNode) -> CGPoint {
        guard let port = component.childNode(withName: "port:\(portID)") else {
            return snapToGrid(component.position)
        }
        return component.convert(port.position, to: self)
    }

    func pathLength(_ points: [CGPoint]) -> CGFloat {
        guard points.count > 1 else { return 0 }
        var total: CGFloat = 0
        for index in 1..<points.count {
            total += abs(points[index].x - points[index - 1].x)
            total += abs(points[index].y - points[index - 1].y)
        }
        return total
    }

    func updateAllWires() {
        for wire in wires {
            updateWire(wire)
        }
    }

    func removeWires(connectedTo component: SKShapeNode) {
        let removedWires = wires.filter { $0.from == component || $0.to == component }
        for wire in removedWires {
            wire.node.removeFromParent()
        }
        wires.removeAll { $0.from == component || $0.to == component }
        updatePortStates()
        updateNetworkStatus()
    }

    func updatePortStates() {
        for component in allComponents() {
            guard let type = componentType(for: component) else { continue }
            for (portDefinition, _) in portPositions(for: type) {
                guard let port = component.childNode(withName: "port:\(portDefinition.id)") as? SKShapeNode else { continue }
                port.fillColor = isPortUsed(portDefinition.id, on: component) ? SKColor(hex: 0x2A9D8F) : SKColor.black
            }
        }

        if let pendingWireStart = pendingWireStart {
            setPortHighlight(on: pendingWireStart, highlighted: true)
        }
    }

    func connectedComponents(to component: SKShapeNode) -> [SKShapeNode] {
        wires.compactMap { wire in
            if wire.from == component { return wire.to }
            if wire.to == component { return wire.from }
            return nil
        }
    }

    func hasConnection(from component: SKShapeNode, using kind: PortKind, to otherType: ComponentType? = nil) -> Bool {
        guard let type = componentType(for: component) else { return false }

        return wires.contains { wire in
            let ownPortID: String
            let otherComponent: SKShapeNode

            if wire.from == component {
                ownPortID = wire.fromPortID
                otherComponent = wire.to
            } else if wire.to == component {
                ownPortID = wire.toPortID
                otherComponent = wire.from
            } else {
                return false
            }

            guard portKind(ownPortID, on: type) == kind else { return false }
            if let otherType = otherType {
                return componentType(for: otherComponent) == otherType
            }
            return true
        }
    }

    func allComponents() -> [SKShapeNode] {
        children.compactMap { $0 as? SKShapeNode }.filter { componentType(for: $0) != nil }
    }

    func updateNetworkStatus() {
        let components = allComponents()
        for component in components {
            guard let type = componentType(for: component) else { continue }
            let neighbors = connectedComponents(to: component)
            let isWorking: Bool

            switch type {
            case .networker:
                isWorking = hasConnection(from: component, using: .network)
            case .computer:
                isWorking = hasConnection(from: component, using: .network, to: .networker)
            case .printerScannerCopier:
                isWorking = hasConnection(from: component, using: .network, to: .networker) ||
                    hasConnection(from: component, using: .peripheral, to: .computer) ||
                    hasConnection(from: component, using: .printerLink, to: .printerScannerCopier)
            case .screen:
                isWorking = hasConnection(from: component, using: .display, to: .computer)
            }

            setStatus(statusText(for: type, component: component, isWorking: isWorking), for: component, working: isWorking)
            updateScreen(component, isWorking: isWorking, neighbors: neighbors)
        }
    }

    func statusText(for type: ComponentType, component: SKShapeNode, isWorking: Bool) -> String {
        if !isWorking { return "offline" }

        switch type {
        case .printerScannerCopier:
            if hasConnection(from: component, using: .network, to: .networker) { return "networked" }
            if hasConnection(from: component, using: .peripheral, to: .computer) { return "local" }
            return "linked"
        case .screen:
            return "signal"
        default:
            return "online"
        }
    }

    func setStatus(_ text: String, for component: SKShapeNode, working: Bool) {
        guard let statusLabel = component.childNode(withName: "statusLabel") as? SKLabelNode else { return }
        statusLabel.text = text
        statusLabel.fontColor = working ? SKColor(hex: 0x95D5B2) : SKColor(hex: 0xE76F51)
    }

    func updateScreen(_ component: SKShapeNode, isWorking: Bool, neighbors: [SKShapeNode]) {
        guard componentType(for: component) == .screen,
              let screenText = component.childNode(withName: "//screenText") as? SKLabelNode,
              let screenSprite = component.childNode(withName: "//screenGif") as? SKSpriteNode else { return }

        if isWorking, neighbors.contains(where: { componentType(for: $0) == .computer }) {
            if runConnectedScreenGIF(on: screenSprite) {
                screenText.isHidden = true
                screenSprite.isHidden = false
            } else {
                screenText.text = connectedScreenGIFLoadFailed ? "GIF unavailable" : "Loading..."
                screenText.isHidden = false
                screenSprite.isHidden = true
            }
        } else {
            screenText.text = "No signal"
            screenText.isHidden = false
            screenSprite.isHidden = true
            screenSprite.removeAction(forKey: "connectedScreenGIF")
        }
    }

    func showRickroll() {
        if hasShownRickroll { return }
        hasShownRickroll = true

        setBoardHidden(true)

        pendingWireStart = nil
        selectedNode = nil
        isDragging = false

        let rickrollLabel = SKLabelNode(text: "You Just Got Rickrolled! ;'D")
        rickrollLabel.name = "rickrollLabel"
        rickrollLabel.position = CGPoint(x: self.frame.midX, y: self.frame.midY)
        rickrollLabel.fontColor = .white
        rickrollLabel.fontSize = 100
        rickrollLabel.fontName = "Helvetica-Bold"
        rickrollLabel.zPosition = 1000
        self.addChild(rickrollLabel)

        run(SKAction.sequence([
            SKAction.wait(forDuration: 5.0),
            SKAction.run { [weak self] in
                guard let self = self else { return }
                rickrollLabel.removeFromParent()
                self.setBoardHidden(false)
            }
        ]))
    }

    func setBoardHidden(_ hidden: Bool) {
        button1.isHidden = hidden
        button2.isHidden = hidden
        button3.isHidden = hidden
        networkerButton.isHidden = hidden
        computerButton.isHidden = hidden
        printerButton.isHidden = hidden
        screenButton.isHidden = hidden

        childNode(withName: "grid")?.isHidden = hidden

        for component in allComponents() {
            component.isHidden = hidden
        }

        for wire in wires {
            wire.node.isHidden = hidden
        }
    }

    func runConnectedScreenGIF(on sprite: SKSpriteNode) -> Bool {
        if sprite.action(forKey: "connectedScreenGIF") != nil { return true }

        if let textures = connectedScreenTextures, !textures.isEmpty {
            sprite.texture = textures.first
            sprite.run(SKAction.repeatForever(SKAction.animate(with: textures, timePerFrame: 0.08)), withKey: "connectedScreenGIF")
            return true
        }

        loadConnectedScreenGIF()
        return false
    }

    func loadConnectedScreenGIF() {
        if isLoadingConnectedScreenGIF || connectedScreenGIFLoadFailed { return }
        isLoadingConnectedScreenGIF = true

        URLSession.shared.dataTask(with: connectedScreenGIFURL) { [weak self] data, _, error in
            guard let self = self else { return }
            let textures = data.flatMap { self.gifTextures(from: $0) } ?? []

            DispatchQueue.main.async {
                self.connectedScreenTextures = textures
                self.isLoadingConnectedScreenGIF = false
                self.connectedScreenGIFLoadFailed = textures.isEmpty
                if let error = error {
                    print("Could not load connected screen GIF: \(error.localizedDescription)")
                }
                self.updateNetworkStatus()
            }
        }.resume()
    }

    func gifTextures(from data: Data) -> [SKTexture] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return [] }
        let frameCount = CGImageSourceGetCount(source)
        var textures = [SKTexture]()

        for index in 0..<frameCount {
            guard let cgImage = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let texture = SKTexture(cgImage: cgImage)
            texture.filteringMode = .nearest
            textures.append(texture)
        }

        return textures
    }
    
    // --- UPDATED MOUSE ACTIONS ---
    override func mouseDown(with event: NSEvent) {
        let location = event.location(in: self)
        
        if button1.state == .on {
            // Create Mode behavior
            self.touchDown(atPoint: location)
        }
        else if button2.state == .on {
            // Select Mode behavior
            let clickedNodes = self.nodes(at: location)
            
            // Look for the first node that is a clone shape
            if let targetNode = clickedNodes.compactMap({ selectableShape(from: $0) }).first {
                
                // Clear out highlight colors on any previously selected item
                if let oldSelection = selectedNode, oldSelection != targetNode {
                    restoreDefaultStroke(for: oldSelection)
                }
                
                selectedNode = targetNode
                isDragging = true
                
                // Turn selection orange to show visual feedback
                selectedNode?.strokeColor = SKColor.orange
            } else {
                // Clicking empty screen space clears current choice selection
                restoreDefaultStroke(for: selectedNode)
                selectedNode = nil
                isDragging = false
            }
        } else if button3.state == .on {
            createComponent(selectedComponentType, at: location)
        }
    }
    
    override func mouseDragged(with event: NSEvent) {
        let location = event.location(in: self)
        
        if button1.state == .on {
            //self.touchMoved(toPoint: location)
        }
        else if button2.state == .on && isDragging {
            // Drag the chosen block dynamically across the coordinates
            if let selectedNode = selectedNode {
                selectedNode.position = snapComponentPosition(location, for: selectedNode)
            }
            updateAllWires()
        }
    }
    
    override func mouseUp(with event: NSEvent) {
        if button1.state == .on {
            // Wires are completed on mouse-down by picking two components.
        }
        else if button2.state == .on {
            isDragging = false
        }
    }
    
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 0x33: // Delete/Backspace Key
            if button2.state == .on, let nodeToDelete = selectedNode {
                removeWires(connectedTo: nodeToDelete)
                nodeToDelete.removeFromParent()
                selectedNode = nil // Clear tracking memory reference
                print("Selected clone item deleted.")
            } else {
                // Default fallback: do nothing
                break
            }
        default:
            break
        }
    }
    
    override func update(_ currentTime: TimeInterval) {
        if (self.lastUpdateTime == 0) {
            self.lastUpdateTime = currentTime
        }
        
        let dt = currentTime - self.lastUpdateTime
        
        for entity in self.entities {
            entity.update(deltaTime: dt)
        }
        
        self.lastUpdateTime = currentTime
    }
    
    var button1 = NSButton()
    var button2 = NSButton()
    var button3 = NSButton()
    var networkerButton = NSButton()
    var computerButton = NSButton()
    var printerButton = NSButton()
    var screenButton = NSButton()
    
    override func didMove(to view: SKView) {
        drawGrid()
        
        // 1. Create Button 1 (Starts Active/Latched)
        button1 = NSButton(title: "Wire", target: self, action: #selector(buttonGroupTapped(_:)))
        button1.setButtonType(.pushOnPushOff)
        button1.bezelStyle = .rounded
        button1.state = .on
        
        // 2. Create Button 2 (Starts Inactive/Unlatched)
        button2 = NSButton(title: "Select", target: self, action: #selector(buttonGroupTapped(_:)))
        button2.setButtonType(.pushOnPushOff)
        button2.bezelStyle = .rounded
        button2.state = .off
        
        button3 = NSButton(title: "Component", target: self, action: #selector(buttonGroupTapped(_:)))
        button3.setButtonType(.pushOnPushOff)
        button3.bezelStyle = .rounded
        button3.state = .off

        networkerButton = makeComponentButton(title: ComponentType.networker.buttonTitle)
        computerButton = makeComponentButton(title: ComponentType.computer.buttonTitle)
        printerButton = makeComponentButton(title: ComponentType.printerScannerCopier.buttonTitle)
        screenButton = makeComponentButton(title: ComponentType.screen.buttonTitle)
        networkerButton.state = .on
        
        // 3. Add them to the SpriteKit View
        if let skView = self.view {
            button1.frame = CGRect(x: 20, y: 20, width: 120, height: 32)
            button2.frame = CGRect(x: 150, y: 20, width: 120, height: 32)
            button3.frame = CGRect(x: 280, y: 20, width: 120, height: 32)
            networkerButton.frame = CGRect(x: 410, y: 20, width: 120, height: 32)
            computerButton.frame = CGRect(x: 540, y: 20, width: 120, height: 32)
            printerButton.frame = CGRect(x: 670, y: 20, width: 120, height: 32)
            screenButton.frame = CGRect(x: 800, y: 20, width: 120, height: 32)
            
            skView.addSubview(button1)
            skView.addSubview(button2)
            skView.addSubview(button3)
            skView.addSubview(networkerButton)
            skView.addSubview(computerButton)
            skView.addSubview(printerButton)
            skView.addSubview(screenButton)
        }
    }

    func makeComponentButton(title: String) -> NSButton {
        let button = NSButton(title: title, target: self, action: #selector(componentButtonTapped(_:)))
        button.setButtonType(.pushOnPushOff)
        button.bezelStyle = .rounded
        button.state = .off
        return button
    }

    @objc func componentButtonTapped(_ sender: NSButton) {
        if sender == networkerButton {
            selectedComponentType = .networker
        } else if sender == computerButton {
            selectedComponentType = .computer
        } else if sender == printerButton {
            selectedComponentType = .printerScannerCopier
        } else if sender == screenButton {
            selectedComponentType = .screen
        }

        networkerButton.state = sender == networkerButton ? .on : .off
        computerButton.state = sender == computerButton ? .on : .off
        printerButton.state = sender == printerButton ? .on : .off
        screenButton.state = sender == screenButton ? .on : .off
        buttonGroupTapped(button3)
    }
    
    // 4. Handle the Radio/Latch Logic Manually
    @objc func buttonGroupTapped(_ sender: NSButton) {
        sender.state = .on
        
        if sender == button1 {
            button2.state = .off
            button3.state = .off
            mode(mode: "c")
        } else if sender == button2 {
            button1.state = .off
            button3.state = .off
            mode(mode: "s")
        } else if sender == button3 {
            button1.state = .off
            button2.state = .off
            mode(mode: "b")
        }
    }
    func mode(mode : String!) {
        if mode == "b" {
            print("Component-create mode: \(selectedComponentType.title)")
            restoreDefaultStroke(for: selectedNode)
            clearPendingWireStart()
            selectedNode = nil
            isDragging = false
        } else if mode == "s" {
            print("select mode")
            clearPendingWireStart()
        } else if mode == "c" {
            print("wire mode")
            restoreDefaultStroke(for: selectedNode)
            selectedNode = nil
            isDragging = false
        }
    }
}
