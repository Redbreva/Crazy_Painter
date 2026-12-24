import Foundation

public enum GameScreenState: Equatable, Sendable {
    case title
    case stageIntro(stageKind: StageKind, loop: Int, timer: Double)
    case playing
    case lifeLost(timer: Double)
    case stageClear(timer: Double)
    case bonusStage(BonusStageState)
    case gameOver(timer: Double)
    case highScoreEntry(initials: [Character], cursorIndex: Int, finalScore: Int)
}

public final class GameEngine: @unchecked Sendable {
    public private(set) var screen: GameScreenState = .title
    public private(set) var board: BoardGraph
    public private(set) var stageRules: StageRuleEngine
    public private(set) var player: PlayerState
    public private(set) var enemies: [EnemyState] = []

    public private(set) var score: Int = 0
    public private(set) var lives: Int = GameConfig.initialLives
    public private(set) var loopNumber: Int = 1 // Displayed as red `>>` markers (loopNumber count)
    public private(set) var currentStageKind: StageKind = .stage1Monkey
    public private(set) var powerModeTimer: Double = 0.0
    public private(set) var powerModeCaptureStreak: Int = 0
    public private(set) var isPaused: Bool = false
    public private(set) var popups: [FloatingPopup] = []
    public private(set) var pendingEvents: [GameEvent] = []

    public let highScoreStore: HighScoreStore
    public var rng: SeededRNG

    private var nextExtraLifeThreshold: Int = GameConfig.extraLifeScore
    private var nextPopupID: Int = 1
    private var paintAudioCooldown: Double = 0.0
    private var commitmentBlockedCooldown: Double = 0.0

    public var highScore: Int {
        max(score, highScoreStore.highestScore)
    }

    public init(
        highScoreStore: HighScoreStore = HighScoreStore(),
        seed: UInt64 = 0xC4A279A1
    ) {
        self.highScoreStore = highScoreStore
        self.rng = SeededRNG(seed: seed)
        let initialBoard = BoardGraph.staggeredClassic(variant: 0)
        self.board = initialBoard
        self.stageRules = StageRuleEngine(stageKind: .stage1Monkey)
        self.player = PlayerState(
            rail: initialBoard.initialPosition(fromGridX: 4, gridY: 0, direction: .right),
            direction: .right
        )
        spawnEntities(resetJumpCharges: true)
    }

    public func startNewGame() {
        score = 0
        lives = GameConfig.initialLives
        loopNumber = 1
        currentStageKind = .stage1Monkey
        nextExtraLifeThreshold = GameConfig.extraLifeScore
        powerModeTimer = 0
        powerModeCaptureStreak = 0
        isPaused = false
        popups.removeAll()
        pendingEvents.removeAll()

        setupBoard(stageKind: .stage1Monkey, loop: 1, resetJumpCharges: true)
        screen = .stageIntro(stageKind: .stage1Monkey, loop: 1, timer: 1.4)
        pendingEvents.append(.gameStarted)
    }

    public func restartGame() {
        startNewGame()
    }

    public func returnToTitle() {
        isPaused = false
        powerModeTimer = 0
        popups.removeAll()
        pendingEvents.removeAll()
        setupBoard(stageKind: .stage1Monkey, loop: 1, resetJumpCharges: true)
        screen = .title
    }

    public func togglePause() {
        switch screen {
        case .playing, .bonusStage, .stageIntro:
            isPaused.toggle()
        default:
            break
        }
    }

    public func setPaused(_ paused: Bool) {
        isPaused = paused
    }

    /// Consumes and returns queued audio/VFX events since the previous frame.
    public func drainEvents() -> [GameEvent] {
        let events = pendingEvents
        pendingEvents.removeAll(keepingCapacity: true)
        return events
    }

    /// Advances the deterministic game simulation by `dt` seconds.
    public func step(dt: Double, input: PlayerInput) {
        guard !isPaused else { return }

        paintAudioCooldown = max(0, paintAudioCooldown - dt)
        commitmentBlockedCooldown = max(0, commitmentBlockedCooldown - dt)
        updatePopups(dt: dt)

        switch screen {
        case .title:
            break

        case .stageIntro(let stageKind, let loop, let timer):
            let remaining = timer - dt
            if remaining <= 0 {
                screen = .playing
            } else {
                screen = .stageIntro(stageKind: stageKind, loop: loop, timer: remaining)
            }

        case .playing:
            stepPlaying(dt: dt, input: input)

        case .lifeLost(let timer):
            let remaining = timer - dt
            if remaining <= 0 {
                lives -= 1
                if lives <= 0 {
                    pendingEvents.append(.gameOver)
                    screen = .gameOver(timer: 2.2)
                } else {
                    powerModeTimer = 0
                    spawnEntities(resetJumpCharges: true)
                    screen = .playing
                }
            } else {
                screen = .lifeLost(timer: remaining)
            }

        case .stageClear(let timer):
            let remaining = timer - dt
            if remaining <= 0 {
                let ladder = AmidakujiLadder.generate(rng: &rng, rungCount: 9 + min(4, loopNumber))
                screen = .bonusStage(BonusStageState(ladder: ladder))
            } else {
                screen = .stageClear(timer: remaining)
            }

        case .bonusStage(var bonus):
            stepBonusStage(&bonus, dt: dt, input: input)
            if case .bonusStage = screen {
                screen = .bonusStage(bonus)
            }

        case .gameOver(let timer):
            let remaining = timer - dt
            if remaining <= 0 {
                if highScoreStore.qualifies(score: score) {
                    screen = .highScoreEntry(initials: ["A", "A", "A"], cursorIndex: 0, finalScore: score)
                } else {
                    returnToTitle()
                }
            } else {
                screen = .gameOver(timer: remaining)
            }

        case .highScoreEntry:
            break
        }
    }

    // MARK: - High Score Entry Helpers

    public func moveHighScoreLetter(delta: Int) {
        guard case .highScoreEntry(var initials, let cursor, let finalScore) = screen else { return }
        let alphabet: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 ")
        let current = initials[cursor]
        let idx = alphabet.firstIndex(of: current) ?? 0
        let nextIdx = (idx + delta + alphabet.count) % alphabet.count
        initials[cursor] = alphabet[nextIdx]
        screen = .highScoreEntry(initials: initials, cursorIndex: cursor, finalScore: finalScore)
    }

    public func moveHighScoreCursor(delta: Int) {
        guard case .highScoreEntry(let initials, let cursor, let finalScore) = screen else { return }
        let nextCursor = max(0, min(2, cursor + delta))
        screen = .highScoreEntry(initials: initials, cursorIndex: nextCursor, finalScore: finalScore)
    }

    public func submitHighScore() {
        guard case .highScoreEntry(let initials, _, let finalScore) = screen else { return }
        highScoreStore.insert(
            initials: String(initials),
            score: finalScore,
            loop: loopNumber,
            stage: currentStageKind.displayNumber
        )
        returnToTitle()
    }

    public func confirmHighScoreCharOrSubmit() {
        guard case .highScoreEntry(let initials, let cursor, let finalScore) = screen else { return }
        if cursor < 2 {
            screen = .highScoreEntry(initials: initials, cursorIndex: cursor + 1, finalScore: finalScore)
        } else {
            submitHighScore()
        }
    }

    internal func beginHighScoreEntryForTesting(score: Int) {
        self.score = score
        screen = .highScoreEntry(initials: ["A", "A", "A"], cursorIndex: 0, finalScore: score)
    }

    public func typeHighScoreCharacter(_ char: Character) {
        guard case .highScoreEntry(var initials, var cursor, let finalScore) = screen else { return }
        let upper = Character(char.uppercased())
        guard upper.isASCII && (upper.isLetter || upper.isNumber || upper == " ") else { return }
        initials[cursor] = upper
        if cursor < 2 {
            cursor += 1
        }
        screen = .highScoreEntry(initials: initials, cursorIndex: cursor, finalScore: finalScore)
    }

    // MARK: - Stage Setup & Playing Loop

    private func setupBoard(stageKind: StageKind, loop: Int, resetJumpCharges: Bool) {
        currentStageKind = stageKind
        let variant = (loop - 1) % 2
        board = BoardGraph.staggeredClassic(variant: variant)
        stageRules.reset(for: stageKind)
        powerModeTimer = 0
        powerModeCaptureStreak = 0
        spawnEntities(resetJumpCharges: resetJumpCharges)
        // Clear the bead under the player's starting intersection on a fresh board
        board.nodes[player.rail.fromNode.rawValue].hasDot = false
    }

    private func spawnEntities(resetJumpCharges: Bool) {
        let charges = resetJumpCharges ? PlayerState.maxJumpCharges : player.jumpCharges
        let startRail = board.initialPosition(fromGridX: 4, gridY: 0, direction: .right)
        player = PlayerState(rail: startRail, direction: .right, jumpCharges: charges)

        let totalEnemies = GameConfig.enemyCount(loop: loopNumber)
        let spawnCoords: [(gridX: Int, gridY: Int, dir: Direction, personality: EnemyPersonality)] = [
            (0, 12, .right, .chaser),
            (10, 12, .left, .flanker),
            (0, 6, .up, .patroller),
            (10, 6, .up, .chaser),
            (4, 12, .left, .flanker),
            (6, 12, .right, .patroller)
        ]

        enemies = (0..<totalEnemies).map { idx in
            let spec = spawnCoords[idx % spawnCoords.count]
            let rail = board.initialPosition(fromGridX: spec.gridX, gridY: spec.gridY, direction: spec.dir)
            return EnemyState(
                id: idx,
                rail: rail,
                direction: spec.dir,
                personality: spec.personality,
                spawnGridX: spec.gridX,
                spawnGridY: spec.gridY
            )
        }
    }

    @discardableResult
    public func triggerJump() -> Bool {
        guard case .playing = screen else { return false }
        guard player.jumpCharges > 0, player.jumpTimer <= 0 else { return false }
        player.jumpCharges -= 1
        player.jumpTimer = PlayerState.jumpDuration
        player.jumpExtension = 0
        pendingEvents.append(.jumpActivated)
        addPopup("JUMP!", at: board.worldPosition(of: player.rail), urgent: false)
        return true
    }

    private func stepPlaying(dt: Double, input: PlayerInput) {
        // Update timers
        if player.jumpTimer > 0 {
            // He stays up while there is still an enemy where he would come down
            let landing = player.jumpTimer - dt < PlayerState.jumpFall && player.jumpTimer >= PlayerState.jumpFall
            if landing, player.jumpExtension < PlayerState.maxJumpExtension, isOverEnemy() {
                player.jumpTimer = PlayerState.jumpFall
                player.jumpExtension += dt
            } else {
                player.jumpTimer = max(0, player.jumpTimer - dt)
                if player.jumpTimer == 0 {
                    player.spawnInvulnTimer = max(player.spawnInvulnTimer, PlayerState.landingGrace)
                }
            }
        }
        if player.spawnInvulnTimer > 0 {
            player.spawnInvulnTimer = max(0, player.spawnInvulnTimer - dt)
        }

        if input.jumpPressed {
            _ = triggerJump()
        }

        if powerModeTimer > 0 {
            powerModeTimer = max(0, powerModeTimer - dt)
            if powerModeTimer <= 0 {
                for i in enemies.indices {
                    if enemies[i].mode == .vulnerable {
                        enemies[i].mode = .chasing
                    }
                }
                pendingEvents.append(.powerModeEnded)
            }
        }

        // Input buffering for turns
        if let pressed = input.pressedDirection {
            player.bufferedInput = BufferedInput(direction: pressed, remainingTime: 0.20)
        } else if let held = input.heldDirection {
            if player.bufferedInput == nil || player.bufferedInput?.direction == held {
                player.bufferedInput = BufferedInput(direction: held, remainingTime: 0.14)
            } else if var buf = player.bufferedInput {
                buf.remainingTime -= dt
                player.bufferedInput = buf.remainingTime > 0 ? buf : BufferedInput(direction: held, remainingTime: 0.14)
            }
        } else if var buf = player.bufferedInput {
            buf.remainingTime -= dt
            player.bufferedInput = buf.remainingTime > 0 ? buf : nil
        }

        let requestedDir = player.bufferedInput?.direction ?? input.heldDirection
        let moveDist = GameConfig.playerSpeed(loop: loopNumber) * dt
        let moveOutput = RailMover.advance(
            position: player.rail,
            currentDirection: player.direction,
            distance: moveDist,
            board: board,
            requestedDirection: requestedDir
        )

        player.rail = moveOutput.position
        player.direction = moveOutput.direction
        player.isMoving = !moveOutput.segments.isEmpty
        if player.isMoving {
            player.animPhase += dt * 10.0
        }
        if moveOutput.consumedBufferedTurn, input.heldDirection == nil {
            player.bufferedInput = nil
        }

        // Apply painting rules
        let paintResult = stageRules.applyTraversal(segments: moveOutput.segments, on: &board)
        if paintResult.paintPointsEarned > 0 {
            awardScore(paintResult.paintPointsEarned)
            if paintAudioCooldown <= 0 {
                pendingEvents.append(.paintTick)
                paintAudioCooldown = 0.085
            }
        }
        if !paintResult.newlyCompletedEdges.isEmpty {
            pendingEvents.append(.edgePainted)
        }
        if paintResult.commitmentBlocked && commitmentBlockedCooldown <= 0 {
            pendingEvents.append(.commitmentBlocked)
            commitmentBlockedCooldown = 0.45
        }

        for (cellID, pts) in paintResult.completedCells {
            awardScore(pts)
            let center = board.cell(cellID).bounds.center
            pendingEvents.append(.cellFilled(isStage2: currentStageKind == .stage2Roller, points: pts, worldPos: center))
            addPopup("+\(pts)", at: center, urgent: false)
        }

        if paintResult.triggeredPowerMode {
            activatePowerMode()
        }

        if paintResult.stageCompleted {
            pendingEvents.append(.stageCleared)
            addPopup("STAGE CLEAR!", at: GridPoint(x: BoardGraph.worldWidth * 0.5, y: BoardGraph.worldHeight * 0.5), urgent: true)
            screen = .stageClear(timer: 1.6)
            return
        }

        // Advance enemies
        stepEnemies(dt: dt)

        // Check player-enemy collisions
        let playerPos = board.worldPosition(of: player.rail)
        for idx in enemies.indices {
            if case .respawning = enemies[idx].mode { continue }
            let enemyPos = board.worldPosition(of: enemies[idx].rail)
            if playerPos.distance(to: enemyPos) < GameConfig.collisionRadius {
                if enemies[idx].mode == .vulnerable {
                    let pts = GameConfig.baseCapturePoints * (1 << min(3, powerModeCaptureStreak))
                    powerModeCaptureStreak += 1
                    awardScore(pts)
                    enemies[idx].mode = .respawning(timer: 3.0)
                    pendingEvents.append(.enemyCaptured(points: pts, worldPos: enemyPos))
                    addPopup("+\(pts)", at: enemyPos, urgent: true)
                } else if !player.isInvulnerable {
                    pendingEvents.append(.lifeLost)
                    screen = .lifeLost(timer: 1.35)
                    return
                }
            }
        }
    }

    /// Whether an enemy that could catch the player is where he would come down, now or by the time he lands.
    private func isOverEnemy() -> Bool {
        func ahead(_ p: GridPoint, _ way: Direction, _ speed: Double) -> GridPoint {
            let d = speed * PlayerState.jumpFall
            switch way {
            case .left: return GridPoint(x: p.x - d, y: p.y)
            case .right: return GridPoint(x: p.x + d, y: p.y)
            case .up: return GridPoint(x: p.x, y: p.y + d)
            case .down: return GridPoint(x: p.x, y: p.y - d)
            }
        }
        let here = board.worldPosition(of: player.rail), reach = GameConfig.collisionRadius * 1.4
        let landing = ahead(here, player.direction, player.isMoving ? GameConfig.playerSpeed(loop: loopNumber) : 0)
        return enemies.contains { enemy in
            guard enemy.mode == .chasing else { return false }
            let there = board.worldPosition(of: enemy.rail)
            let later = ahead(there, enemy.direction, GameConfig.enemySpeed(loop: loopNumber, stageKind: currentStageKind, mode: enemy.mode))
            return here.distance(to: there) < reach || landing.distance(to: later) < reach
        }
    }

    private func activatePowerMode() {
        powerModeTimer = GameConfig.powerModeDuration(loop: loopNumber)
        powerModeCaptureStreak = 0
        EnemyAI.reverseActiveEnemies(&enemies)
        pendingEvents.append(.powerModeStarted)
        addPopup("POWER MODE!", at: GridPoint(x: BoardGraph.worldWidth * 0.5, y: BoardGraph.worldHeight * 0.55), urgent: true)
    }

    private func stepEnemies(dt: Double) {
        let playerPos = board.worldPosition(of: player.rail)
        let snapshot = enemies

        for idx in enemies.indices {
            switch enemies[idx].mode {
            case .respawning(let timer):
                let next = timer - dt
                if next <= 0 {
                    let spec = enemies[idx]
                    enemies[idx].rail = board.initialPosition(
                        fromGridX: spec.spawnGridX,
                        gridY: spec.spawnGridY,
                        direction: spec.spawnDirection
                    )
                    enemies[idx].direction = spec.spawnDirection
                    enemies[idx].mode = powerModeTimer > 0 ? .vulnerable : .chasing
                } else {
                    enemies[idx].mode = .respawning(timer: next)
                }
                continue

            case .chasing, .vulnerable:
                break
            }

            let speed = GameConfig.enemySpeed(loop: loopNumber, stageKind: currentStageKind, mode: enemies[idx].mode)
            enemies[idx].animPhase += dt * (enemies[idx].mode == .vulnerable ? 12.0 : 8.0)

            let enemySnapshot = enemies[idx]
            let out = RailMover.advance(
                position: enemySnapshot.rail,
                currentDirection: enemySnapshot.direction,
                distance: speed * dt,
                board: board,
                requestedDirection: nil,
                chooseAtIntersection: { [self] nodeID, incomingDir in
                    EnemyAI.chooseNextDirection(
                        for: enemySnapshot,
                        at: nodeID,
                        incomingDirection: incomingDir,
                        playerWorldPos: playerPos,
                        playerDirection: player.direction,
                        allEnemies: snapshot,
                        board: board,
                        rng: &rng
                    )
                }
            )
            enemies[idx].rail = out.position
            enemies[idx].direction = out.direction
        }
    }

    private func stepBonusStage(_ bonus: inout BonusStageState, dt: Double, input: PlayerInput) {
        switch bonus.phase {
        case .pacing:
            let speed = 2.4 + Double(loopNumber - 1) * 0.25
            bonus.paceLane += bonus.paceDirection * speed * dt
            if bonus.paceLane >= Double(AmidakujiLadder.laneCount - 1) {
                bonus.paceLane = Double(AmidakujiLadder.laneCount - 1)
                bonus.paceDirection = -1.0
            } else if bonus.paceLane <= 0.0 {
                bonus.paceLane = 0.0
                bonus.paceDirection = 1.0
            }

            if input.jumpPressed || input.pressedDirection == .down {
                if bonus.triggerDrop() {
                    pendingEvents.append(.bonusDrop)
                }
            }

        case .dropping(let progress, let waypoints, let endLane):
            let nextProgress = progress + dt * 0.55
            if nextProgress >= 1.0 {
                let won = (endLane == bonus.ladder.bananaLane)
                if won {
                    awardScore(AmidakujiLadder.bonusPoints)
                    pendingEvents.append(.bonusWon(points: AmidakujiLadder.bonusPoints))
                } else {
                    pendingEvents.append(.bonusMissed)
                }
                bonus.phase = .result(won: won, timer: 1.7, waypoints: waypoints, endLane: endLane)
            } else {
                bonus.phase = .dropping(progress: nextProgress, waypoints: waypoints, endLane: endLane)
            }

        case .result(_, let timer, let waypoints, let endLane):
            let remaining = timer - dt
            if remaining <= 0 {
                advanceAfterBonusStage()
            } else {
                let won = (endLane == bonus.ladder.bananaLane)
                bonus.phase = .result(won: won, timer: remaining, waypoints: waypoints, endLane: endLane)
            }
        }
    }

    private func advanceAfterBonusStage() {
        let nextStage: StageKind
        if currentStageKind == .stage1Monkey {
            nextStage = .stage2Roller
        } else {
            nextStage = .stage1Monkey
            loopNumber += 1
        }
        setupBoard(stageKind: nextStage, loop: loopNumber, resetJumpCharges: false)
        // Replenish jump charges up to 3 on a new stage
        player.jumpCharges = PlayerState.maxJumpCharges
        screen = .stageIntro(stageKind: nextStage, loop: loopNumber, timer: 1.5)
    }

    private func awardScore(_ points: Int) {
        score += points
        while score >= nextExtraLifeThreshold {
            lives += 1
            nextExtraLifeThreshold += GameConfig.extraLifeScore
            pendingEvents.append(.extraLife)
            addPopup("1UP!", at: board.worldPosition(of: player.rail), urgent: true)
        }
    }

    private func addPopup(_ text: String, at pos: GridPoint, urgent: Bool) {
        popups.append(FloatingPopup(id: nextPopupID, text: text, worldPos: pos, remainingTime: 0.95, isUrgent: urgent))
        nextPopupID += 1
    }

    private func updatePopups(dt: Double) {
        for i in popups.indices {
            popups[i].remainingTime -= dt
            popups[i].worldPos.y += dt * 22.0
        }
        popups.removeAll { $0.remainingTime <= 0 }
    }

    // MARK: - Test & Determinism Helpers

    /// Runs a deterministic 60 Hz simulation trace for CI & verification.
    public static func runDeterminismTrace(ticks: Int = 600) -> String {
        let engine = GameEngine(highScoreStore: HighScoreStore(fileURL: nil), seed: 0x12345678)
        engine.startNewGame()
        let script: [Direction] = [.right, .up, .left, .down]
        for t in 0..<ticks {
            let dir = script[(t / 45) % script.count]
            let input = PlayerInput(
                heldDirection: dir,
                pressedDirection: (t % 45 == 0) ? dir : nil,
                jumpPressed: (t == 180)
            )
            engine.step(dt: GameConfig.fixedDeltaTime, input: input)
            _ = engine.drainEvents()
        }
        let pos = engine.board.worldPosition(of: engine.player.rail)
        let painted = engine.board.edges.filter { $0.paintState == .painted }.count
        return "TRACE OK ticks=\(ticks) score=\(engine.score) lives=\(engine.lives) painted=\(painted) pos=(\(Int(pos.x)),\(Int(pos.y)))"
    }

    // MARK: - Snapshot Helpers (used by CLI --snapshot)

    /// Deterministically prepares a rich mid-action stage board for automated screenshots.
    public func prepareSnapshotStage(stageKind: StageKind, loop: Int = 1) {
        score = stageKind == .stage1Monkey ? 1480 : 3260
        lives = 3
        loopNumber = loop
        isPaused = false
        popups.removeAll()
        pendingEvents.removeAll()
        setupBoard(stageKind: stageKind, loop: loop, resetJumpCharges: true)
        screen = .playing

        // Fill a few representative cells & clear their boundary beads so gameplay looks lively
        let filledIndices = stageKind == .stage1Monkey
            ? [0, 1, 5]
            : [0, 2, 6]
        for idx in filledIndices where idx < board.cells.count {
            board.cells[idx].isFilled = true
            for eid in board.cells[idx].boundaryEdges {
                board.edges[eid.rawValue].paintState = .painted
                for j in board.edges[eid.rawValue].dots.indices {
                    board.edges[eid.rawValue].dots[j].isCollected = true
                }
                board.nodes[board.edges[eid.rawValue].nodeA.rawValue].hasDot = false
                board.nodes[board.edges[eid.rawValue].nodeB.rawValue].hasDot = false
            }
        }

        if stageKind == .stage2Roller {
            let committedIdx = min(4, board.cells.count - 1)
            let cid = board.cells[committedIdx].id
            stageRules.setCommittedForSnapshot([cid])
            if let firstEdge = board.cells[committedIdx].boundaryEdges.first {
                for j in board.edges[firstEdge.rawValue].dots.indices {
                    board.edges[firstEdge.rawValue].dots[j].isCollected = true
                }
            }
            player.rail = board.initialPosition(fromGridX: 4, gridY: 4, direction: .left)
            player.direction = .left
            player.isMoving = true
            player.animPhase = 0.0
            player.spawnInvulnTimer = 0
            addPopup("+400", at: board.cell(board.cells[2].id).bounds.center, urgent: false)
        } else {
            player.rail = board.initialPosition(fromGridX: 4, gridY: 4, direction: .right)
            player.direction = .right
            player.isMoving = true
            player.animPhase = 1.0
            player.spawnInvulnTimer = 0
            addPopup("+150", at: board.cell(board.cells[0].id).bounds.center, urgent: false)
        }

        // Spread enemies across valid staggered-board intersections (variant 0)
        let poses: [(Int, Int, Direction)] = [
            (6, 10, .left),
            (8, 6, .down),
            (2, 9, .right),
            (10, 9, .down)
        ]
        for i in enemies.indices {
            let p = poses[i % poses.count]
            enemies[i].rail = board.initialPosition(fromGridX: p.0, gridY: p.1, direction: p.2)
            enemies[i].direction = p.2
            enemies[i].animPhase = Double(i % 2)
        }
    }

    /// Deterministically prepares the Amidakuji Bonus Stage mid-drop with a visible golden trail.
    public func prepareSnapshotBonusStage() {
        score = 2640
        lives = 3
        loopNumber = 1
        currentStageKind = .stage1Monkey
        isPaused = false
        popups.removeAll()
        pendingEvents.removeAll()
        var bonusRng = SeededRNG(seed: 0xB0415_2027)
        let ladder = AmidakujiLadder.generate(rng: &bonusRng, rungCount: 10)
        var bonus = BonusStageState(ladder: ladder)
        bonus.paceLane = Double(ladder.bananaLane)
        _ = bonus.triggerDrop()
        if case .dropping(_, let waypoints, let endLane) = bonus.phase {
            bonus.phase = .dropping(progress: 0.62, waypoints: waypoints, endLane: endLane)
        }
        screen = .bonusStage(bonus)
    }
}
