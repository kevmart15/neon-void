// NEON VOID — Twin-Stick Arena Shooter
// Native macOS application using SpriteKit
// Controls: WASD move, Mouse aim, Click shoot, E bomb

import AppKit
import SpriteKit

// MARK: - Constants
let WIN_W: CGFloat = 1200
let WIN_H: CGFloat = 800
let PLAYER_SPEED: CGFloat = 300
let BULLET_SPEED: CGFloat = 600
let FIRE_RATE: TimeInterval = 0.15
let RAPID_FIRE_RATE: TimeInterval = 0.07
let INVINCIBLE_TIME: TimeInterval = 2.0

let COLOR_BG       = NSColor(red: 0.04, green: 0.04, blue: 0.07, alpha: 1)
let COLOR_CYAN     = NSColor(red: 0, green: 1, blue: 1, alpha: 1)
let COLOR_PINK     = NSColor(red: 1, green: 0, blue: 0.67, alpha: 1)
let COLOR_RED      = NSColor(red: 1, green: 0.13, blue: 0.27, alpha: 1)
let COLOR_ORANGE   = NSColor(red: 1, green: 0.53, blue: 0, alpha: 1)
let COLOR_GREEN    = NSColor(red: 0, green: 1, blue: 0.4, alpha: 1)
let COLOR_PURPLE   = NSColor(red: 0.53, green: 0.27, blue: 1, alpha: 1)
let COLOR_YELLOW   = NSColor(red: 1, green: 0.9, blue: 0, alpha: 1)
let COLOR_BLUE     = NSColor(red: 0.27, green: 0.53, blue: 1, alpha: 1)

// MARK: - Utility
func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(hi, max(lo, v)) }
func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
    let dx = a.x - b.x; let dy = a.y - b.y; return sqrt(dx*dx + dy*dy)
}
func angle(_ from: CGPoint, _ to: CGPoint) -> CGFloat { atan2(to.y - from.y, to.x - from.x) }
func randF(_ lo: CGFloat, _ hi: CGFloat) -> CGFloat { CGFloat.random(in: lo...hi) }
func randEdge() -> CGPoint {
    let edge = Int.random(in: 0...3)
    switch edge {
    case 0: return CGPoint(x: randF(0, WIN_W), y: WIN_H + 40)
    case 1: return CGPoint(x: WIN_W + 40, y: randF(0, WIN_H))
    case 2: return CGPoint(x: randF(0, WIN_W), y: -40)
    default: return CGPoint(x: -40, y: randF(0, WIN_H))
    }
}

// MARK: - Particle Texture
func makeGlowTexture(radius: CGFloat) -> SKTexture {
    let sz = radius * 4
    let img = NSImage(size: NSSize(width: sz, height: sz))
    img.lockFocus()
    let ctx = NSGraphicsContext.current!.cgContext
    let center = sz / 2
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
        colors: [CGColor.white, CGColor(red: 1, green: 1, blue: 1, alpha: 0)] as CFArray,
        locations: [0, 1])!
    ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: center, y: center),
        startRadius: 0, endCenter: CGPoint(x: center, y: center),
        endRadius: center, options: [])
    img.unlockFocus()
    return SKTexture(image: img)
}

// MARK: - Audio Manager
class AudioManager {
    static let shared = AudioManager()
    func play(_ name: String) {
        // Minimal system sounds for feedback
        NSSound(named: NSSound.Name(name))?.play()
    }
}

// MARK: - Enemy Types
enum EnemyType: String {
    case wanderer, chaser, orbiter, splitter, tank, mini
    var color: NSColor {
        switch self {
        case .wanderer: return COLOR_PINK
        case .chaser: return COLOR_RED
        case .orbiter: return COLOR_ORANGE
        case .splitter: return COLOR_GREEN
        case .tank: return COLOR_PURPLE
        case .mini: return COLOR_GREEN
        }
    }
    var hp: Int {
        switch self {
        case .tank: return 5
        case .orbiter: return 2
        default: return 1
        }
    }
    var speed: CGFloat {
        switch self {
        case .wanderer: return 80
        case .chaser: return 150
        case .orbiter: return 100
        case .splitter: return 110
        case .tank: return 45
        case .mini: return 180
        }
    }
    var radius: CGFloat {
        switch self {
        case .tank: return 25
        case .mini: return 8
        default: return 14
        }
    }
    var score: Int {
        switch self {
        case .wanderer: return 10
        case .chaser: return 25
        case .orbiter: return 50
        case .splitter: return 30
        case .tank: return 100
        case .mini: return 15
        }
    }
}

// MARK: - Power-Up Types
enum PowerUpType {
    case rapidFire, shield, bomb, extraLife
    var color: NSColor {
        switch self {
        case .rapidFire: return COLOR_BLUE
        case .shield: return COLOR_CYAN
        case .bomb: return COLOR_RED
        case .extraLife: return COLOR_GREEN
        }
    }
    var label: String {
        switch self {
        case .rapidFire: return "RAPID"
        case .shield: return "SHIELD"
        case .bomb: return "BOMB"
        case .extraLife: return "+1 UP"
        }
    }
}

// MARK: - Enemy Node
class EnemyNode: SKShapeNode {
    var type: EnemyType = .wanderer
    var hp = 1
    var moveAngle: CGFloat = 0
    var orbitAngle: CGFloat = 0
    var orbitCenter: CGPoint = .zero
    var shootTimer: TimeInterval = 0
    var wanderTimer: TimeInterval = 0
    var flashTimer: TimeInterval = 0
}

// MARK: - Game Scene
class GameScene: SKScene {
    // State
    var gameState: String = "menu"  // menu, playing, waveClear, gameOver
    var score = 0
    var highScore = UserDefaults.standard.integer(forKey: "neonvoid_hi")
    var lives = 3
    var wave = 0
    var combo = 0
    var comboTimer: TimeInterval = 0
    var shakeIntensity: CGFloat = 0
    var flashAlpha: CGFloat = 0
    var waveTimer: TimeInterval = 0
    var spawnQueue: [EnemyType] = []
    var spawnTimer: TimeInterval = 0

    // Timers
    var lastTime: TimeInterval = 0
    var shootCooldown: TimeInterval = 0
    var invincibleTimer: TimeInterval = 0
    var rapidFireTimer: TimeInterval = 0
    var hasShield = false
    var hasBomb = false

    // Input
    var keysDown: Set<UInt16> = []
    var mousePos = CGPoint(x: WIN_W/2, y: WIN_H/2)
    var mouseDown = false

    // Nodes
    var playerNode: SKShapeNode!
    var playerTrail: SKEmitterNode!
    var cameraNode: SKCameraNode!
    var hudScore: SKLabelNode!
    var hudWave: SKLabelNode!
    var hudLives: SKLabelNode!
    var hudCombo: SKLabelNode!
    var shieldRing: SKShapeNode!
    var bgGridNode: SKNode!
    var flashOverlay: SKShapeNode!
    var menuContainer: SKNode!
    var gameOverContainer: SKNode!
    var bombIndicator: SKShapeNode!

    var bullets: [SKShapeNode] = []
    var enemies: [EnemyNode] = []
    var enemyBullets: [SKShapeNode] = []
    var powerUps: [SKShapeNode] = []
    var particles: [SKNode] = []
    var floatingTexts: [SKLabelNode] = []
    var stars: [SKShapeNode] = []

    let glowTex = makeGlowTexture(radius: 8)

    override func didMove(to view: SKView) {
        backgroundColor = COLOR_BG
        anchorPoint = CGPoint(x: 0, y: 0)

        cameraNode = SKCameraNode()
        cameraNode.position = CGPoint(x: WIN_W/2, y: WIN_H/2)
        addChild(cameraNode)
        camera = cameraNode

        setupBackground()
        setupPlayer()
        setupHUD()
        setupFlash()
        setupMenu()
        setupGameOver()

        // Mouse tracking
        let area = NSTrackingArea(rect: view.bounds,
            options: [.activeAlways, .mouseMoved, .inVisibleRect],
            owner: view, userInfo: nil)
        view.addTrackingArea(area)
    }

    // MARK: - Setup
    func setupBackground() {
        bgGridNode = SKNode()
        addChild(bgGridNode)
        let gridSpacing: CGFloat = 60
        // Vertical lines
        var x: CGFloat = 0
        while x <= WIN_W {
            let line = SKShapeNode(rectOf: CGSize(width: 1, height: WIN_H))
            line.position = CGPoint(x: x, y: WIN_H/2)
            line.fillColor = NSColor(white: 0.12, alpha: 1)
            line.strokeColor = .clear
            bgGridNode.addChild(line)
            x += gridSpacing
        }
        // Horizontal lines
        var y: CGFloat = 0
        while y <= WIN_H {
            let line = SKShapeNode(rectOf: CGSize(width: WIN_W, height: 1))
            line.position = CGPoint(x: WIN_W/2, y: y)
            line.fillColor = NSColor(white: 0.12, alpha: 1)
            line.strokeColor = .clear
            bgGridNode.addChild(line)
            y += gridSpacing
        }
        // Stars
        for _ in 0..<80 {
            let star = SKShapeNode(circleOfRadius: randF(0.5, 2))
            star.position = CGPoint(x: randF(0, WIN_W), y: randF(0, WIN_H))
            star.fillColor = NSColor(white: randF(0.3, 0.7), alpha: 1)
            star.strokeColor = .clear
            star.glowWidth = randF(0, 1.5)
            bgGridNode.addChild(star)
            stars.append(star)
        }
    }

    func setupPlayer() {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 16, y: 0))
        path.addLine(to: CGPoint(x: -10, y: -10))
        path.addLine(to: CGPoint(x: -6, y: 0))
        path.addLine(to: CGPoint(x: -10, y: 10))
        path.closeSubpath()
        playerNode = SKShapeNode(path: path)
        playerNode.fillColor = NSColor(red: 0, green: 1, blue: 1, alpha: 0.3)
        playerNode.strokeColor = COLOR_CYAN
        playerNode.lineWidth = 2
        playerNode.glowWidth = 4
        playerNode.position = CGPoint(x: WIN_W/2, y: WIN_H/2)
        playerNode.zPosition = 10
        playerNode.isHidden = true
        addChild(playerNode)

        shieldRing = SKShapeNode(circleOfRadius: 22)
        shieldRing.strokeColor = COLOR_CYAN
        shieldRing.lineWidth = 2
        shieldRing.glowWidth = 6
        shieldRing.fillColor = NSColor(red: 0, green: 1, blue: 1, alpha: 0.08)
        shieldRing.isHidden = true
        playerNode.addChild(shieldRing)

        bombIndicator = SKShapeNode(circleOfRadius: 5)
        bombIndicator.fillColor = COLOR_RED
        bombIndicator.strokeColor = .clear
        bombIndicator.glowWidth = 3
        bombIndicator.position = CGPoint(x: 0, y: -18)
        bombIndicator.isHidden = true
        playerNode.addChild(bombIndicator)
    }

    func setupHUD() {
        hudScore = makeLabel("0", size: 24, pos: CGPoint(x: 10, y: WIN_H - 30), align: .left)
        hudScore.fontColor = .white
        hudScore.zPosition = 100
        addChild(hudScore)

        hudWave = makeLabel("WAVE 1", size: 16, pos: CGPoint(x: WIN_W/2, y: WIN_H - 25), align: .center)
        hudWave.fontColor = NSColor(white: 0.5, alpha: 1)
        hudWave.zPosition = 100
        addChild(hudWave)

        hudLives = makeLabel("", size: 18, pos: CGPoint(x: WIN_W - 10, y: WIN_H - 30), align: .right)
        hudLives.fontColor = COLOR_CYAN
        hudLives.zPosition = 100
        addChild(hudLives)

        hudCombo = makeLabel("", size: 32, pos: CGPoint(x: WIN_W/2, y: WIN_H - 60), align: .center)
        hudCombo.fontColor = COLOR_YELLOW
        hudCombo.zPosition = 100
        addChild(hudCombo)

        for node in [hudScore!, hudWave!, hudLives!, hudCombo!] { node.isHidden = true }
    }

    func setupFlash() {
        flashOverlay = SKShapeNode(rectOf: CGSize(width: WIN_W + 100, height: WIN_H + 100))
        flashOverlay.position = CGPoint(x: WIN_W/2, y: WIN_H/2)
        flashOverlay.fillColor = .white
        flashOverlay.strokeColor = .clear
        flashOverlay.alpha = 0
        flashOverlay.zPosition = 200
        addChild(flashOverlay)
    }

    func setupMenu() {
        menuContainer = SKNode()
        menuContainer.zPosition = 150
        addChild(menuContainer)

        let title = makeLabel("NEON VOID", size: 72, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 + 100), align: .center)
        title.fontColor = COLOR_CYAN
        menuContainer.addChild(title)

        // Glow duplicate
        let titleGlow = title.copy() as! SKLabelNode
        titleGlow.fontColor = COLOR_CYAN
        titleGlow.alpha = 0.4
        titleGlow.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.2, duration: 1.5),
            SKAction.fadeAlpha(to: 0.5, duration: 1.5),
        ])))
        menuContainer.addChild(titleGlow)

        let sub = makeLabel("TWIN-STICK ARENA SHOOTER", size: 14, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 + 40), align: .center)
        sub.fontColor = NSColor(white: 0.5, alpha: 1)
        menuContainer.addChild(sub)

        let start = makeLabel("CLICK TO START", size: 22, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 40), align: .center)
        start.fontColor = .white
        start.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.fadeAlpha(to: 0.3, duration: 0.8),
            SKAction.fadeAlpha(to: 1, duration: 0.8),
        ])))
        menuContainer.addChild(start)

        let controls = makeLabel("WASD move  |  Mouse aim  |  Click shoot  |  E bomb", size: 13,
            pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 120), align: .center)
        controls.fontColor = NSColor(white: 0.35, alpha: 1)
        menuContainer.addChild(controls)

        if highScore > 0 {
            let hi = makeLabel("HIGH SCORE: \(highScore)", size: 16,
                pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 80), align: .center)
            hi.fontColor = COLOR_YELLOW
            menuContainer.addChild(hi)
        }
    }

    func setupGameOver() {
        gameOverContainer = SKNode()
        gameOverContainer.zPosition = 150
        gameOverContainer.isHidden = true
        addChild(gameOverContainer)
    }

    func showGameOver() {
        gameOverContainer.removeAllChildren()
        gameOverContainer.isHidden = false

        let t = makeLabel("GAME OVER", size: 64, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 + 80), align: .center)
        t.fontColor = COLOR_RED
        gameOverContainer.addChild(t)

        let s = makeLabel("SCORE: \(score)", size: 28, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 + 10), align: .center)
        s.fontColor = .white
        gameOverContainer.addChild(s)

        let w = makeLabel("WAVE \(wave)", size: 18, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 25), align: .center)
        w.fontColor = NSColor(white: 0.5, alpha: 1)
        gameOverContainer.addChild(w)

        if score > highScore {
            highScore = score
            UserDefaults.standard.set(highScore, forKey: "neonvoid_hi")
            let n = makeLabel("NEW HIGH SCORE!", size: 20, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 60), align: .center)
            n.fontColor = COLOR_YELLOW
            n.run(SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.4, duration: 0.5),
                SKAction.fadeAlpha(to: 1, duration: 0.5),
            ])))
            gameOverContainer.addChild(n)
        }

        let r = makeLabel("CLICK TO RESTART", size: 20, pos: CGPoint(x: WIN_W/2, y: WIN_H/2 - 120), align: .center)
        r.fontColor = .white
        r.alpha = 0
        r.run(SKAction.sequence([
            SKAction.wait(forDuration: 1),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 1, duration: 0.6),
                SKAction.fadeAlpha(to: 0.3, duration: 0.6),
            ]))
        ]))
        gameOverContainer.addChild(r)
    }

    func makeLabel(_ text: String, size: CGFloat, pos: CGPoint, align: SKLabelHorizontalAlignmentMode) -> SKLabelNode {
        let l = SKLabelNode(fontNamed: "Courier-Bold")
        l.text = text
        l.fontSize = size
        l.position = pos
        l.horizontalAlignmentMode = align
        l.verticalAlignmentMode = .center
        return l
    }

    // MARK: - Game Start / Reset
    func startGame() {
        menuContainer.isHidden = true
        gameOverContainer.isHidden = true
        playerNode.isHidden = false
        playerNode.position = CGPoint(x: WIN_W/2, y: WIN_H/2)
        for n in [hudScore!, hudWave!, hudLives!, hudCombo!] { n.isHidden = false }

        score = 0; lives = 3; wave = 0; combo = 0; comboTimer = 0
        invincibleTimer = 0; rapidFireTimer = 0; hasShield = false; hasBomb = false
        shieldRing.isHidden = true; bombIndicator.isHidden = true

        clearAll()
        gameState = "playing"
        nextWave()
    }

    func clearAll() {
        for b in bullets { b.removeFromParent() }; bullets.removeAll()
        for e in enemies { e.removeFromParent() }; enemies.removeAll()
        for b in enemyBullets { b.removeFromParent() }; enemyBullets.removeAll()
        for p in powerUps { p.removeFromParent() }; powerUps.removeAll()
        for p in particles { p.removeFromParent() }; particles.removeAll()
        for t in floatingTexts { t.removeFromParent() }; floatingTexts.removeAll()
        spawnQueue.removeAll()
    }

    // MARK: - Wave System
    func nextWave() {
        wave += 1
        hudWave.text = "WAVE \(wave)"
        spawnQueue = buildWave(wave)
        spawnTimer = 0
        showWaveText("WAVE \(wave)")
    }

    func buildWave(_ w: Int) -> [EnemyType] {
        var list: [EnemyType] = []
        let wanderers = max(2, 5 - w / 3)
        let chasers = w >= 2 ? min(8, w) : 0
        let orbiters = w >= 4 ? min(4, (w - 2) / 2) : 0
        let splitters = w >= 5 ? min(5, (w - 3) / 2) : 0
        let tanks = (w >= 5 && w % 5 == 0) ? max(1, w / 5) : 0
        for _ in 0..<wanderers { list.append(.wanderer) }
        for _ in 0..<chasers { list.append(.chaser) }
        for _ in 0..<orbiters { list.append(.orbiter) }
        for _ in 0..<splitters { list.append(.splitter) }
        for _ in 0..<tanks { list.append(.tank) }
        list.shuffle()
        return list
    }

    func showWaveText(_ text: String) {
        let l = makeLabel(text, size: 48, pos: CGPoint(x: WIN_W/2, y: WIN_H/2), align: .center)
        l.fontColor = .white
        l.alpha = 0
        l.zPosition = 50
        addChild(l)
        l.run(SKAction.sequence([
            SKAction.fadeAlpha(to: 1, duration: 0.3),
            SKAction.wait(forDuration: 1),
            SKAction.fadeAlpha(to: 0, duration: 0.5),
            SKAction.removeFromParent()
        ]))
    }

    // MARK: - Spawn
    func spawnEnemy(_ type: EnemyType, at pos: CGPoint? = nil) {
        let r = type.radius
        let node: EnemyNode
        switch type {
        case .wanderer:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: 0, y: r)); p.addLine(to: CGPoint(x: r, y: 0))
            p.addLine(to: CGPoint(x: 0, y: -r)); p.addLine(to: CGPoint(x: -r, y: 0)); p.closeSubpath()
            node = EnemyNode(path: p)
        case .chaser, .mini:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: r, y: 0))
            p.addLine(to: CGPoint(x: -r*0.7, y: r*0.7))
            p.addLine(to: CGPoint(x: -r*0.4, y: 0))
            p.addLine(to: CGPoint(x: -r*0.7, y: -r*0.7)); p.closeSubpath()
            node = EnemyNode(path: p)
        case .orbiter:
            node = EnemyNode(circleOfRadius: r * 0.6)
            let ring = SKShapeNode(circleOfRadius: r)
            ring.strokeColor = type.color; ring.lineWidth = 1.5; ring.fillColor = .clear
            node.addChild(ring)
        case .splitter:
            let p = CGMutablePath()
            for i in 0..<6 {
                let a = CGFloat(i) * .pi / 3
                let pt = CGPoint(x: cos(a) * r, y: sin(a) * r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            node = EnemyNode(path: p)
        case .tank:
            node = EnemyNode(rectOf: CGSize(width: r*2, height: r*2))
            let cross = SKShapeNode()
            let cp = CGMutablePath()
            cp.move(to: CGPoint(x: -r*0.5, y: 0)); cp.addLine(to: CGPoint(x: r*0.5, y: 0))
            cp.move(to: CGPoint(x: 0, y: -r*0.5)); cp.addLine(to: CGPoint(x: 0, y: r*0.5))
            cross.path = cp; cross.strokeColor = type.color; cross.lineWidth = 2
            node.addChild(cross)
        }
        node.type = type
        node.hp = type.hp
        node.fillColor = type.color.withAlphaComponent(0.25)
        node.strokeColor = type.color
        node.lineWidth = 2
        node.glowWidth = 3
        node.position = pos ?? randEdge()
        node.moveAngle = randF(0, .pi * 2)
        node.orbitCenter = CGPoint(x: randF(100, WIN_W-100), y: randF(100, WIN_H-100))
        node.orbitAngle = randF(0, .pi * 2)
        node.shootTimer = TimeInterval(randF(1.5, 3))
        node.wanderTimer = TimeInterval(randF(1, 3))
        node.zPosition = 5
        addChild(node)
        enemies.append(node)
    }

    func spawnPowerUp(at pos: CGPoint) {
        guard Float.random(in: 0...1) < 0.15 else { return }
        let r = Float.random(in: 0...1)
        let type: PowerUpType
        if r < 0.35 { type = .rapidFire }
        else if r < 0.65 { type = .shield }
        else if r < 0.80 { type = .bomb }
        else { type = .extraLife }

        let node = SKShapeNode(circleOfRadius: 10)
        node.fillColor = type.color.withAlphaComponent(0.3)
        node.strokeColor = type.color
        node.lineWidth = 2
        node.glowWidth = 5
        node.position = pos
        node.zPosition = 4
        node.name = type.label
        node.run(SKAction.repeatForever(SKAction.sequence([
            SKAction.scale(to: 1.2, duration: 0.5),
            SKAction.scale(to: 0.8, duration: 0.5),
        ])))
        // Despawn after 8 seconds
        node.run(SKAction.sequence([
            SKAction.wait(forDuration: 6),
            SKAction.repeatForever(SKAction.sequence([
                SKAction.fadeAlpha(to: 0.2, duration: 0.15),
                SKAction.fadeAlpha(to: 1, duration: 0.15),
            ])),
        ]))
        node.run(SKAction.sequence([
            SKAction.wait(forDuration: 8),
            SKAction.run { [weak self] in self?.powerUps.removeAll { $0 === node } },
            SKAction.removeFromParent(),
        ]))
        addChild(node)
        powerUps.append(node)
    }

    // MARK: - Shooting
    func shootBullet() {
        let a = angle(playerNode.position, mousePos)
        let spread = randF(-0.04, 0.04)
        let b = SKShapeNode(circleOfRadius: 3)
        b.fillColor = COLOR_CYAN
        b.strokeColor = COLOR_CYAN
        b.glowWidth = 4
        b.position = playerNode.position
        b.zPosition = 8
        b.name = "\(a + spread)"  // store angle in name (hack)
        addChild(b)
        bullets.append(b)
        shootCooldown = rapidFireTimer > 0 ? RAPID_FIRE_RATE : FIRE_RATE

        // Muzzle flash
        spawnParticles(at: playerNode.position, color: COLOR_CYAN, count: 2, speed: 100, life: 0.15)
    }

    func shootEnemyBullet(from pos: CGPoint, toward target: CGPoint) {
        let a = angle(pos, target)
        let b = SKShapeNode(circleOfRadius: 3)
        b.fillColor = COLOR_ORANGE
        b.strokeColor = COLOR_ORANGE
        b.glowWidth = 3
        b.position = pos
        b.zPosition = 7
        b.name = "eb_\(a)"
        addChild(b)
        enemyBullets.append(b)
    }

    // MARK: - Particles
    func spawnParticles(at pos: CGPoint, color: NSColor, count: Int, speed: CGFloat, life: TimeInterval) {
        for _ in 0..<count {
            let p = SKShapeNode(circleOfRadius: randF(1, 3))
            p.fillColor = color
            p.strokeColor = .clear
            p.glowWidth = 2
            p.position = pos
            p.zPosition = 3
            let a = randF(0, .pi * 2)
            let s = randF(speed * 0.5, speed)
            let dx = cos(a) * s; let dy = sin(a) * s
            p.name = "pt_\(dx)_\(dy)"
            addChild(p)
            particles.append(p)
            p.run(SKAction.sequence([
                SKAction.group([
                    SKAction.fadeAlpha(to: 0, duration: life),
                    SKAction.scale(to: 0.1, duration: life),
                ]),
                SKAction.run { [weak self] in self?.particles.removeAll { $0 === p } },
                SKAction.removeFromParent(),
            ]))
        }
    }

    func spawnExplosion(at pos: CGPoint, color: NSColor, big: Bool = false) {
        let count = big ? 30 : 15
        let speed: CGFloat = big ? 250 : 150
        spawnParticles(at: pos, color: color, count: count, speed: speed, life: big ? 0.6 : 0.4)
        addShake(big ? 8 : 3)
        doFlash(color, alpha: big ? 0.15 : 0.05)
    }

    // MARK: - Floating Text
    func spawnFloatingText(_ text: String, at pos: CGPoint, color: NSColor) {
        let l = makeLabel(text, size: 16, pos: pos, align: .center)
        l.fontColor = color
        l.zPosition = 50
        addChild(l)
        floatingTexts.append(l)
        l.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: 0, y: 40, duration: 0.8),
                SKAction.fadeAlpha(to: 0, duration: 0.8),
            ]),
            SKAction.run { [weak self] in self?.floatingTexts.removeAll { $0 === l } },
            SKAction.removeFromParent(),
        ]))
    }

    // MARK: - Effects
    func addShake(_ intensity: CGFloat) { shakeIntensity = max(shakeIntensity, intensity) }
    func doFlash(_ color: NSColor, alpha: CGFloat) {
        flashOverlay.fillColor = color
        flashOverlay.alpha = alpha
    }

    func activateBomb() {
        guard hasBomb else { return }
        hasBomb = false
        bombIndicator.isHidden = true

        // Shockwave ring
        let ring = SKShapeNode(circleOfRadius: 10)
        ring.strokeColor = COLOR_RED
        ring.lineWidth = 4
        ring.glowWidth = 8
        ring.fillColor = .clear
        ring.position = playerNode.position
        ring.zPosition = 15
        addChild(ring)
        ring.run(SKAction.sequence([
            SKAction.group([
                SKAction.scale(to: 40, duration: 0.6),
                SKAction.fadeAlpha(to: 0, duration: 0.6),
            ]),
            SKAction.removeFromParent()
        ]))

        for e in enemies {
            spawnExplosion(at: e.position, color: e.type.color, big: true)
            score += e.type.score
            spawnFloatingText("+\(e.type.score)", at: e.position, color: e.type.color)
            e.removeFromParent()
        }
        enemies.removeAll()
        addShake(15)
        doFlash(.white, alpha: 0.3)
    }

    // MARK: - Damage
    func playerHit() {
        if invincibleTimer > 0 { return }
        if hasShield {
            hasShield = false
            shieldRing.isHidden = true
            spawnParticles(at: playerNode.position, color: COLOR_CYAN, count: 20, speed: 200, life: 0.5)
            addShake(5)
            invincibleTimer = 0.5
            return
        }
        lives -= 1
        addShake(12)
        doFlash(COLOR_RED, alpha: 0.3)
        spawnParticles(at: playerNode.position, color: COLOR_CYAN, count: 25, speed: 200, life: 0.5)
        combo = 0
        if lives <= 0 {
            gameState = "gameOver"
            playerNode.isHidden = true
            showGameOver()
        } else {
            invincibleTimer = INVINCIBLE_TIME
            // Damage all enemies on screen
            for e in enemies { e.hp -= 1 }
        }
    }

    func damageEnemy(_ enemy: EnemyNode) {
        enemy.hp -= 1
        enemy.flashTimer = 0.08
        if enemy.hp <= 0 {
            killEnemy(enemy)
        }
    }

    func killEnemy(_ enemy: EnemyNode) {
        spawnExplosion(at: enemy.position, color: enemy.type.color, big: enemy.type == .tank)
        score += enemy.type.score * max(1, combo)
        combo += 1
        comboTimer = 1.5

        let text = combo > 1 ? "+\(enemy.type.score * combo) x\(combo)" : "+\(enemy.type.score)"
        spawnFloatingText(text, at: enemy.position, color: enemy.type.color)

        spawnPowerUp(at: enemy.position)

        // Splitter spawns mini enemies
        if enemy.type == .splitter {
            for _ in 0..<2 {
                let offset = CGPoint(x: randF(-20, 20), y: randF(-20, 20))
                let pos = CGPoint(x: enemy.position.x + offset.x, y: enemy.position.y + offset.y)
                spawnEnemy(.mini, at: pos)
            }
        }

        enemies.removeAll { $0 === enemy }
        enemy.removeFromParent()
    }

    // MARK: - Input
    override func keyDown(with event: NSEvent) { keysDown.insert(event.keyCode) }
    override func keyUp(with event: NSEvent) { keysDown.remove(event.keyCode) }
    override func mouseMoved(with event: NSEvent) {
        mousePos = event.location(in: self)
    }
    override func mouseDragged(with event: NSEvent) {
        mousePos = event.location(in: self)
    }
    override func mouseDown(with event: NSEvent) {
        mousePos = event.location(in: self)
        mouseDown = true
        if gameState == "menu" { startGame() }
        else if gameState == "gameOver" {
            if waveTimer > 1 { startGame() }  // prevent accidental restart
        }
    }
    override func mouseUp(with event: NSEvent) { mouseDown = false }

    // MARK: - Update
    override func update(_ currentTime: TimeInterval) {
        let dt: TimeInterval
        if lastTime == 0 { dt = 1.0/60.0 } else { dt = min(currentTime - lastTime, 1.0/30.0) }
        lastTime = currentTime

        guard gameState == "playing" || gameState == "waveClear" else {
            // Animate stars on menu/gameover
            for star in stars {
                star.alpha = CGFloat(0.3 + 0.3 * sin(currentTime * 2 + Double(star.position.x)))
            }
            if gameState == "gameOver" { waveTimer += dt }
            // Decay shake/flash
            shakeIntensity *= CGFloat(max(0, 1 - dt * 12))
            flashOverlay.alpha *= CGFloat(max(0, 1 - dt * 8))
            updateCamera()
            return
        }

        updatePlayer(dt)
        updateBullets(dt)
        updateEnemies(dt)
        updateEnemyBullets(dt)
        updateParticles(dt)
        checkCollisions()
        updateSpawning(dt)
        updateTimers(dt)
        updateHUD()
        updateCamera()
    }

    func updatePlayer(_ dt: TimeInterval) {
        var dx: CGFloat = 0, dy: CGFloat = 0
        if keysDown.contains(13) || keysDown.contains(126) { dy += 1 }  // W, Up
        if keysDown.contains(1) || keysDown.contains(125) { dy -= 1 }   // S, Down
        if keysDown.contains(0) || keysDown.contains(123) { dx -= 1 }   // A, Left
        if keysDown.contains(2) || keysDown.contains(124) { dx += 1 }   // D, Right
        let len = sqrt(dx*dx + dy*dy)
        if len > 0 { dx /= len; dy /= len }

        playerNode.position.x += dx * PLAYER_SPEED * CGFloat(dt)
        playerNode.position.y += dy * PLAYER_SPEED * CGFloat(dt)
        playerNode.position.x = clamp(playerNode.position.x, 16, WIN_W - 16)
        playerNode.position.y = clamp(playerNode.position.y, 16, WIN_H - 16)

        playerNode.zRotation = angle(playerNode.position, mousePos)

        // Blink when invincible
        if invincibleTimer > 0 {
            playerNode.alpha = sin(invincibleTimer * 15) > 0 ? 1 : 0.2
        } else {
            playerNode.alpha = 1
        }

        // Shooting
        shootCooldown -= dt
        if mouseDown && shootCooldown <= 0 && gameState == "playing" { shootBullet() }

        // Bomb (E key = keyCode 14)
        if keysDown.contains(14) && hasBomb { activateBomb(); keysDown.remove(14) }
    }

    func updateBullets(_ dt: TimeInterval) {
        var toRemove: [Int] = []
        for (i, b) in bullets.enumerated() {
            guard let name = b.name, let a = Double(name) else { toRemove.append(i); continue }
            b.position.x += cos(CGFloat(a)) * BULLET_SPEED * CGFloat(dt)
            b.position.y += sin(CGFloat(a)) * BULLET_SPEED * CGFloat(dt)
            if b.position.x < -20 || b.position.x > WIN_W+20 || b.position.y < -20 || b.position.y > WIN_H+20 {
                toRemove.append(i)
            }
        }
        for i in toRemove.reversed() {
            bullets[i].removeFromParent()
            bullets.remove(at: i)
        }
    }

    func updateEnemyBullets(_ dt: TimeInterval) {
        var toRemove: [Int] = []
        for (i, b) in enemyBullets.enumerated() {
            guard let name = b.name, name.hasPrefix("eb_"), let a = Double(name.dropFirst(3)) else {
                toRemove.append(i); continue
            }
            b.position.x += cos(CGFloat(a)) * 200 * CGFloat(dt)
            b.position.y += sin(CGFloat(a)) * 200 * CGFloat(dt)
            if b.position.x < -20 || b.position.x > WIN_W+20 || b.position.y < -20 || b.position.y > WIN_H+20 {
                toRemove.append(i)
            }
        }
        for i in toRemove.reversed() {
            enemyBullets[i].removeFromParent()
            enemyBullets.remove(at: i)
        }
    }

    func updateEnemies(_ dt: TimeInterval) {
        let pp = playerNode.position
        for e in enemies {
            // Flash effect on hit
            if e.flashTimer > 0 {
                e.flashTimer -= dt
                e.fillColor = .white
                e.strokeColor = .white
            } else {
                e.fillColor = e.type.color.withAlphaComponent(0.25)
                e.strokeColor = e.type.color
            }

            let speed = e.type.speed * CGFloat(dt)
            switch e.type {
            case .wanderer:
                e.wanderTimer -= dt
                if e.wanderTimer <= 0 {
                    e.moveAngle = randF(0, .pi * 2)
                    e.wanderTimer = TimeInterval(randF(1, 3))
                }
                e.position.x += cos(e.moveAngle) * speed
                e.position.y += sin(e.moveAngle) * speed
                e.zRotation += CGFloat(dt) * 2
                // Bounce off edges
                if e.position.x < 20 || e.position.x > WIN_W - 20 { e.moveAngle = .pi - e.moveAngle }
                if e.position.y < 20 || e.position.y > WIN_H - 20 { e.moveAngle = -e.moveAngle }
                e.position.x = clamp(e.position.x, 10, WIN_W - 10)
                e.position.y = clamp(e.position.y, 10, WIN_H - 10)

            case .chaser, .mini:
                let a = angle(e.position, pp)
                e.position.x += cos(a) * speed
                e.position.y += sin(a) * speed
                e.zRotation = a

            case .orbiter:
                e.orbitAngle += CGFloat(dt) * 1.2
                let r: CGFloat = 80
                let targetX = e.orbitCenter.x + cos(e.orbitAngle) * r
                let targetY = e.orbitCenter.y + sin(e.orbitAngle) * r
                e.position.x += (targetX - e.position.x) * CGFloat(dt) * 3
                e.position.y += (targetY - e.position.y) * CGFloat(dt) * 3
                e.shootTimer -= dt
                if e.shootTimer <= 0 {
                    shootEnemyBullet(from: e.position, toward: pp)
                    e.shootTimer = TimeInterval(randF(1.5, 2.5))
                }

            case .splitter:
                let a = angle(e.position, pp)
                e.position.x += cos(a) * speed
                e.position.y += sin(a) * speed
                e.zRotation += CGFloat(dt) * 1.5

            case .tank:
                let a = angle(e.position, pp)
                e.position.x += cos(a) * speed
                e.position.y += sin(a) * speed
                e.zRotation += CGFloat(dt) * 0.5
            }
        }
    }

    func updateParticles(_ dt: TimeInterval) {
        for p in particles {
            guard let name = p.name, name.hasPrefix("pt_") else { continue }
            let parts = name.dropFirst(3).split(separator: "_")
            guard parts.count == 2, let dx = Double(parts[0]), let dy = Double(parts[1]) else { continue }
            p.position.x += CGFloat(dx) * CGFloat(dt)
            p.position.y += CGFloat(dy) * CGFloat(dt)
        }
    }

    func checkCollisions() {
        guard gameState == "playing" else { return }
        let pp = playerNode.position

        // Bullets vs Enemies
        var bulletsToRemove: Set<Int> = []
        for (bi, b) in bullets.enumerated() {
            for e in enemies {
                if dist(b.position, e.position) < e.type.radius + 5 {
                    bulletsToRemove.insert(bi)
                    damageEnemy(e)
                    spawnParticles(at: b.position, color: e.type.color, count: 3, speed: 80, life: 0.2)
                    break
                }
            }
        }
        for i in bulletsToRemove.sorted().reversed() {
            bullets[i].removeFromParent()
            bullets.remove(at: i)
        }

        // Player vs Enemies
        if invincibleTimer <= 0 {
            for e in enemies {
                if dist(pp, e.position) < e.type.radius + 14 {
                    playerHit()
                    break
                }
            }
        }

        // Player vs Enemy Bullets
        if invincibleTimer <= 0 {
            var ebToRemove: [Int] = []
            for (i, b) in enemyBullets.enumerated() {
                if dist(pp, b.position) < 16 {
                    ebToRemove.append(i)
                    playerHit()
                    break
                }
            }
            for i in ebToRemove.reversed() {
                enemyBullets[i].removeFromParent()
                enemyBullets.remove(at: i)
            }
        }

        // Player vs Power-ups
        var puToRemove: [Int] = []
        for (i, p) in powerUps.enumerated() {
            if dist(pp, p.position) < 24 {
                puToRemove.append(i)
                collectPowerUp(p)
            }
        }
        for i in puToRemove.reversed() {
            powerUps[i].removeFromParent()
            powerUps.remove(at: i)
        }
    }

    func collectPowerUp(_ node: SKShapeNode) {
        guard let name = node.name else { return }
        spawnParticles(at: node.position, color: node.strokeColor, count: 10, speed: 120, life: 0.4)
        var label = ""
        if name == "RAPID" { rapidFireTimer = 5; label = "RAPID FIRE" }
        else if name == "SHIELD" { hasShield = true; shieldRing.isHidden = false; label = "SHIELD" }
        else if name == "BOMB" { hasBomb = true; bombIndicator.isHidden = false; label = "BOMB READY" }
        else if name == "+1 UP" { lives += 1; label = "EXTRA LIFE" }
        spawnFloatingText(label, at: CGPoint(x: node.position.x, y: node.position.y + 15), color: node.strokeColor)
    }

    func updateSpawning(_ dt: TimeInterval) {
        if !spawnQueue.isEmpty {
            spawnTimer -= dt
            if spawnTimer <= 0 {
                spawnEnemy(spawnQueue.removeFirst())
                spawnTimer = 0.4
            }
        }

        // Check wave complete
        if spawnQueue.isEmpty && enemies.isEmpty && gameState == "playing" {
            // Wave clear bonus
            let bonus = wave * 50
            score += bonus
            spawnFloatingText("WAVE CLEAR +\(bonus)", at: CGPoint(x: WIN_W/2, y: WIN_H/2 + 30), color: COLOR_YELLOW)

            gameState = "waveClear"
            waveTimer = 0
        }

        if gameState == "waveClear" {
            waveTimer += dt
            if waveTimer >= 2.0 {
                gameState = "playing"
                nextWave()
            }
        }
    }

    func updateTimers(_ dt: TimeInterval) {
        invincibleTimer = max(0, invincibleTimer - dt)
        rapidFireTimer = max(0, rapidFireTimer - dt)
        comboTimer -= dt
        if comboTimer <= 0 { combo = 0 }

        shakeIntensity *= CGFloat(max(0, 1 - dt * 10))
        flashOverlay.alpha *= CGFloat(max(0, 1 - dt * 6))
    }

    func updateHUD() {
        hudScore.text = "\(score)"
        hudLives.text = String(repeating: "♥ ", count: lives)
        hudCombo.text = combo > 1 ? "x\(combo)" : ""
        hudCombo.fontColor = combo > 5 ? COLOR_RED : (combo > 3 ? COLOR_ORANGE : COLOR_YELLOW)
    }

    func updateCamera() {
        let ox = shakeIntensity > 0.5 ? randF(-shakeIntensity, shakeIntensity) : 0
        let oy = shakeIntensity > 0.5 ? randF(-shakeIntensity, shakeIntensity) : 0
        cameraNode.position = CGPoint(x: WIN_W/2 + ox, y: WIN_H/2 + oy)
    }
}

// MARK: - Game View (accepts first responder)
class GameView: SKView {
    override var acceptsFirstResponder: Bool { return true }
}

// MARK: - App Delegate
class AppDelegate: NSObject, NSApplicationDelegate {
    var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        let rect = NSRect(x: 0, y: 0, width: WIN_W, height: WIN_H)
        window = NSWindow(contentRect: rect,
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered, defer: false)
        window.title = "NEON VOID"
        window.center()
        window.backgroundColor = NSColor.black

        let skView = GameView(frame: rect)
        skView.showsFPS = false
        skView.showsNodeCount = false
        skView.ignoresSiblingOrder = true
        window.contentView = skView

        let scene = GameScene(size: CGSize(width: WIN_W, height: WIN_H))
        scene.scaleMode = .aspectFit
        skView.presentScene(scene)

        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(skView)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { return true }
}

// MARK: - Main
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.activate(ignoringOtherApps: true)
app.run()
