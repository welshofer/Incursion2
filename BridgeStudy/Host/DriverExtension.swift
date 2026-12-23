// Included in the staged driver file only, retaining private simulation ownership.
extension TankArenaMatchDriver {
    func stageCrossing(_ deployment: Crossing.Deployment) throws {
        guard isSolo else { throw CocoaError(.featureUnsupported) }
        let sim = try Crossing.read().simulation(heavy: deployment.heavy, duel: deployment.duel,
            field: deployment.field, lane: deployment.lane)
        mapSelection = deployment.field.base
        matchRules = mapSelection.config.rules
        matchRules.maxPlayers = deployment.field.playerCount
        clearInput()
        accumulator = 0
        lastTime = nil
        finished = false
        finishing = false
        simulation = sim
        latest = sim.playerSnapshot(forPlayerIndex: localPlayerIndex)
    }
}
