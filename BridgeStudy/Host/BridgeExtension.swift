extension GodotMatchBridge {
    func setUpCrossing(_ variant: String) throws {
        guard let deployment = Crossing.Deployment(variant) else { throw CocoaError(.fileReadCorruptFile) }
        try driver.stageCrossing(deployment)
        studyVariant = variant
        studyRound += 1
        fog.reset()
        if let snapshot = driver.latest {
            fog.ingest(snapshot, playerIndex: driver.localPlayerIndex)
        }
        sendSnapshot(force: true)
    }
}
