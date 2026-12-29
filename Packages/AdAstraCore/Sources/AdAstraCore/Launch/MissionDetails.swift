public struct MissionDetails: Sendable, Equatable {
  public struct Vehicle: Sendable, Equatable {
    public var version: String?
    public var booster: String?
    public var ship: String?
    public var dragon: Bool?

    public init(version: String? = nil, booster: String? = nil, ship: String? = nil, dragon: Bool? = nil) {
      self.version = version
      self.booster = booster
      self.ship = ship
      self.dragon = dragon
    }
  }

  public var photoID: String?
  public var vehicle: Vehicle?
  public var boosterSerial: String?
  public var boosterFlight: Int?
  public var payload: String?
  public var launchSite: String?
  /// The planned place, whether or not the landing worked.
  public var landingSite: String?

  public init(
    photoID: String? = nil, vehicle: Vehicle? = nil, boosterSerial: String? = nil, boosterFlight: Int? = nil,
    payload: String? = nil, launchSite: String? = nil, landingSite: String? = nil
  ) {
    self.photoID = photoID
    self.vehicle = vehicle
    self.boosterSerial = boosterSerial
    self.boosterFlight = boosterFlight
    self.payload = payload
    self.launchSite = launchSite
    self.landingSite = landingSite
  }
}
