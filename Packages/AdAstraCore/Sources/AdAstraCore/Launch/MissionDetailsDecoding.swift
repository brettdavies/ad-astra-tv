struct RawMission: Decodable {
  struct Vehicle: Decodable {
    let version: Lossy<String>?
    let booster: Lossy<String>?
    let ship: Lossy<String>?
    let dragon: Lossy<Bool>?
  }

  struct Booster: Decodable {
    let serial: Lossy<String>?
    let flight: Lossy<Int>?
  }

  let photo: Lossy<String>?
  let vehicle: Lossy<Vehicle>?
  let booster: Lossy<Booster>?
  let payload: Lossy<String>?
  let launchSite: Lossy<String>?
  let landingSite: Lossy<String>?
}

extension MissionDetails {
  init(_ raw: RawMission) {
    let booster = raw.booster?.value
    self.init(
      photoID: raw.photo?.value,
      vehicle: (raw.vehicle?.value).map(Vehicle.init),
      boosterSerial: CatalogDecoder.words(booster?.serial?.value),
      boosterFlight: (booster?.flight?.value).flatMap { $0 >= 1 ? $0 : nil },
      payload: CatalogDecoder.words(raw.payload?.value),
      launchSite: CatalogDecoder.words(raw.launchSite?.value),
      landingSite: CatalogDecoder.words(raw.landingSite?.value)
    )
  }
}

private extension MissionDetails.Vehicle {
  init(_ raw: RawMission.Vehicle) {
    self.init(
      version: CatalogDecoder.words(raw.version?.value), booster: CatalogDecoder.words(raw.booster?.value),
      ship: CatalogDecoder.words(raw.ship?.value), dragon: raw.dragon?.value
    )
  }
}
