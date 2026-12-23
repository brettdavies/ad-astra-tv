extension AppAlert {
  var title: String {
    switch self {
    case .couldNotReconnect: "Couldn't Reconnect"
    case .cannotPlay: "This Video Can't Play"
    }
  }

  var message: String {
    switch self {
    case .couldNotReconnect(let video): "\(video.title) isn't coming back yet."
    case .cannotPlay(let video): "\(video.title) can't be played right now."
    }
  }
}
