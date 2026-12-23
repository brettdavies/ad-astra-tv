import CoreGraphics
import CoreText
import CryptoKit
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct ScriptError: Error, CustomStringConvertible {
  let description: String
}

let env = ProcessInfo.processInfo.environment
let files = FileManager.default

func setting(_ name: String) throws -> String {
  guard let value = env[name], !value.isEmpty else { throw ScriptError(description: "\(name) is not set") }
  return value
}

func trimmed(_ data: Data) -> String {
  (String(bytes: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Git's own diagnostics stay out of the returned text, which the caller parses; on success they go to the build log.
func run(_ tool: String, _ arguments: [String], git: Bool = false) throws -> String {
  let process = Process()
  process.executableURL = URL(fileURLWithPath: tool)
  process.arguments = arguments
  if git {
    process.environment = env.filter { !$0.key.hasPrefix("GIT_") }
  }
  let output = Pipe()
  let diagnostics = git ? Pipe() : output
  process.standardOutput = output
  process.standardError = diagnostics
  try process.run()
  let text = trimmed(output.fileHandleForReading.readDataToEndOfFile())
  let diagnosticText = git ? trimmed(diagnostics.fileHandleForReading.readDataToEndOfFile()) : ""
  process.waitUntilExit()
  guard process.terminationStatus == 0 else {
    let command = ([URL(fileURLWithPath: tool).lastPathComponent] + arguments).joined(separator: " ")
    throw ScriptError(description: "\(command) failed: \([text, diagnosticText].filter { !$0.isEmpty }.joined(separator: " "))")
  }
  if !diagnosticText.isEmpty {
    FileHandle.standardError.write(Data((diagnosticText + "\n").utf8))
  }
  return text
}

// MARK: Number

struct BuildNumber {
  let version: String
  let label: String
}

func buildNumber(sourceRoot: String, fallback: String) -> BuildNumber {
  func git(_ arguments: [String]) throws -> String {
    try run("/usr/bin/git", ["--no-optional-locks", "-C", sourceRoot] + arguments, git: true)
  }
  let count: Int
  do {
    let printed = try git(["rev-list", "--count", "HEAD"])
    guard let parsed = Int(printed), parsed > 0 else { throw ScriptError(description: "git printed \(printed)") }
    count = parsed
  } catch {
    print("note: number-icon: no git history to count (\(error)), so the number is CURRENT_PROJECT_VERSION (\(fallback))")
    return BuildNumber(version: fallback, label: fallback)
  }
  if (try? git(["rev-parse", "--is-shallow-repository"])) == "true" {
    print("warning: number-icon: this is a shallow clone, so \(count) counts only the commits fetched; git fetch --unshallow gives the full count")
  }
  let dirty: Bool
  do {
    dirty = try !git(["status", "--porcelain", "--untracked-files=normal"]).isEmpty
  } catch {
    print("note: number-icon: cannot read the state of the tree (\(error)), so the icon is marked with a +")
    dirty = true
  }
  return BuildNumber(version: String(count), label: dirty ? "\(count)+" : String(count))
}

// MARK: Drawing

enum Layout {
  static let heightShare = 0.5
  static let widthShare = 0.7
  static let edgeShare = 0.03
  static let weightAxis = 0x7767_6874 // the "wght" variation axis of the system font
}

func glyphPath(_ text: String) -> CGPath {
  let heavy = CTFontDescriptorCreateWithAttributes([kCTFontVariationAttribute: [Layout.weightAxis: 800]] as CFDictionary)
  let font = CTFontCreateCopyWithAttributes(CTFontCreateUIFontForLanguage(.system, 100, nil)!, 100, nil, heavy)
  let line = CTLineCreateWithAttributedString(
    NSAttributedString(string: text, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
  )
  let path = CGMutablePath()
  for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
    let count = CTRunGetGlyphCount(run)
    var glyphs = [CGGlyph](repeating: 0, count: count)
    var positions = [CGPoint](repeating: .zero, count: count)
    CTRunGetGlyphs(run, CFRange(location: 0, length: 0), &glyphs)
    CTRunGetPositions(run, CFRange(location: 0, length: 0), &positions)
    for (glyph, position) in zip(glyphs, positions) {
      guard let outline = CTFontCreatePathForGlyph(font, glyph, nil) else { continue }
      path.addPath(outline, transform: CGAffineTransform(translationX: position.x, y: position.y))
    }
  }
  return path
}

func renderNumber(_ text: String, width: Int, height: Int) throws -> CGImage {
  let outline = glyphPath(text)
  let ink = outline.boundingBoxOfPath
  guard ink.width > 0, ink.height > 0 else { throw ScriptError(description: "no glyphs for \(text)") }
  let edge = Layout.edgeShare * ink.height
  let scale = min(
    Layout.heightShare * Double(height) / (ink.height + 2 * edge),
    Layout.widthShare * Double(width) / (ink.width + 2 * edge)
  )
  guard let context = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
  )
  else { throw ScriptError(description: "cannot make a \(width)x\(height) bitmap") }
  context.translateBy(x: Double(width) / 2 - ink.midX * scale, y: Double(height) / 2 - ink.midY * scale)
  context.scaleBy(x: scale, y: scale)
  context.setLineJoin(.round)
  context.setLineWidth(2 * edge)
  context.setStrokeColor(CGColor(red: 0, green: 0, blue: 0, alpha: 0.9))
  context.addPath(outline)
  context.strokePath()
  context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
  context.addPath(outline)
  context.fillPath()
  guard let image = context.makeImage() else { throw ScriptError(description: "cannot read back the bitmap") }
  return image
}

func writePNG(_ image: CGImage, to url: URL) throws {
  guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
  else { throw ScriptError(description: "cannot write \(url.path)") }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else { throw ScriptError(description: "cannot write \(url.path)") }
}

// MARK: Catalog

func jsonFile(_ url: URL) throws -> [String: Any] {
  try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
}

func writeJSON(_ object: [String: Any], to url: URL) throws {
  try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}

func pixelSize(of url: URL) throws -> (width: Int, height: Int) {
  guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let width = properties[kCGImagePropertyPixelWidth] as? Int,
        let height = properties[kCGImagePropertyPixelHeight] as? Int
  else { throw ScriptError(description: "cannot read the size of \(url.path)") }
  return (width, height)
}

let numberLayer = "Number"
let info: [String: Any] = ["author": "xcode", "version": 1]

func addNumberLayer(toStack stack: URL, label: String) throws {
  let background = stack.appendingPathComponent("Background.imagestacklayer/Content.imageset")
  let size = try pixelSize(of: background.appendingPathComponent("background@1x.png"))
  let layer = stack.appendingPathComponent("\(numberLayer).imagestacklayer")
  let imageSet = layer.appendingPathComponent("Content.imageset")
  try files.createDirectory(at: imageSet, withIntermediateDirectories: true)
  try writeJSON(["info": info], to: layer.appendingPathComponent("Contents.json"))
  var images: [[String: Any]] = []
  for scale in 1 ... 2 {
    let name = "number@\(scale)x.png"
    try writePNG(
      renderNumber(label, width: size.width * scale, height: size.height * scale),
      to: imageSet.appendingPathComponent(name)
    )
    images.append(["idiom": "tv", "filename": name, "scale": "\(scale)x"])
  }
  try writeJSON(["images": images, "info": info], to: imageSet.appendingPathComponent("Contents.json"))
  let stackContents = stack.appendingPathComponent("Contents.json")
  var contents = try jsonFile(stackContents)
  let layers = (contents["layers"] as? [[String: Any]] ?? []).filter { $0["filename"] as? String != "\(numberLayer).imagestacklayer" }
  contents["layers"] = [["filename": "\(numberLayer).imagestacklayer"]] + layers
  try writeJSON(contents, to: stackContents)
}

func numberedCatalog(from source: URL, into work: URL, label: String) throws -> URL {
  try? files.removeItem(at: work)
  try files.createDirectory(at: work, withIntermediateDirectories: true)
  let copy = work.appendingPathComponent(source.lastPathComponent)
  try files.copyItem(at: source, to: copy)
  let stacks = files.enumerator(at: copy, includingPropertiesForKeys: nil)?
    .compactMap { $0 as? URL }.filter { $0.pathExtension == "imagestack" } ?? []
  guard !stacks.isEmpty else { throw ScriptError(description: "no image stacks in \(source.path)") }
  for stack in stacks { try addNumberLayer(toStack: stack, label: label) }
  return copy
}

func compile(catalog: URL, into output: URL, partialPlist: URL) throws {
  try files.createDirectory(at: output, withIntermediateDirectories: true)
  _ = try run("/usr/bin/xcrun", [
    "actool", catalog.path, "--compile", output.path,
    "--platform", setting("PLATFORM_NAME"),
    "--minimum-deployment-target", setting("TVOS_DEPLOYMENT_TARGET"),
    "--target-device", "tv",
    "--app-icon", setting("ASSETCATALOG_COMPILER_APPICON_NAME"),
    "--output-partial-info-plist", partialPlist.path,
    "--compress-pngs", "--enable-on-demand-resources", "YES", "--development-region", "en",
    "--output-format", "human-readable-text", "--notices", "--warnings",
  ])
}

// MARK: Cache and product

func digest(of urls: [URL], extra: [String]) throws -> String {
  var hasher = SHA256()
  for item in extra { hasher.update(data: Data(item.utf8)) }
  for url in urls {
    hasher.update(data: Data(url.path.utf8))
    try hasher.update(data: Data(contentsOf: url))
  }
  return hasher.finalize().map { String(format: "%02x", $0) }.joined()
}

func regularFiles(under root: URL) -> [URL] {
  (files.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey])?.compactMap { $0 as? URL } ?? [])
    .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
    .sorted { $0.path < $1.path }
}

func setBundleVersion(_ version: String, inPlist url: URL) throws {
  var format = PropertyListSerialization.PropertyListFormat.xml
  guard var plist = try PropertyListSerialization.propertyList(
    from: Data(contentsOf: url), options: [], format: &format
  ) as? [String: Any]
  else { throw ScriptError(description: "\(url.path) is not a dictionary") }
  guard plist["CFBundleVersion"] as? String != version else { return }
  plist["CFBundleVersion"] = version
  try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0).write(to: url, options: .atomic)
}

func install(_ cached: URL, over product: URL) throws {
  let current = try? Data(contentsOf: product)
  let wanted = try Data(contentsOf: cached)
  guard current != wanted else { return }
  try wanted.write(to: product, options: .atomic)
}

func numberIcon(_ number: BuildNumber) throws {
  let catalog = try URL(fileURLWithPath: setting("SRCROOT")).appendingPathComponent("App/Assets.xcassets")
  let cache = try URL(fileURLWithPath: setting("DERIVED_FILE_DIR")).appendingPathComponent("number-icon")
  let cachedCar = cache.appendingPathComponent("Assets.car")
  let keyFile = cache.appendingPathComponent("key")

  let script = try URL(fileURLWithPath: setting("SRCROOT")).appendingPathComponent("scripts/number-icon.swift")
  let key = try digest(
    of: regularFiles(under: catalog) + [script],
    extra: [number.label, setting("PLATFORM_NAME"), setting("TVOS_DEPLOYMENT_TARGET")]
  )
  if (try? String(contentsOf: keyFile, encoding: .utf8)) != key || !files.fileExists(atPath: cachedCar.path) {
    try? files.removeItem(at: cache)
    let work = cache.appendingPathComponent("work")
    let numbered = try numberedCatalog(from: catalog, into: work, label: number.label)
    try compile(catalog: numbered, into: work.appendingPathComponent("out"), partialPlist: work.appendingPathComponent("partial.plist"))
    try files.moveItem(at: work.appendingPathComponent("out/Assets.car"), to: cachedCar)
    try? files.removeItem(at: work)
    try key.write(to: keyFile, atomically: true, encoding: .utf8)
  }
  let resources = try URL(fileURLWithPath: setting("TARGET_BUILD_DIR"))
    .appendingPathComponent(setting("UNLOCALIZED_RESOURCES_FOLDER_PATH"))
  try install(cachedCar, over: resources.appendingPathComponent("Assets.car"))
  print("note: number-icon: icon shows \(number.label)")
}

func numberBuild() throws {
  let number = try buildNumber(sourceRoot: setting("SRCROOT"), fallback: setting("CURRENT_PROJECT_VERSION"))
  try setBundleVersion(
    number.version,
    inPlist: URL(fileURLWithPath: setting("TARGET_BUILD_DIR")).appendingPathComponent(setting("INFOPLIST_PATH"))
  )
  if env["ASSETCATALOG_COMPILER_APPICON_NAME"]?.isEmpty == false {
    do {
      try numberIcon(number)
    } catch {
      print("warning: number-icon: CFBundleVersion is \(number.version), but the icon was not updated and may show an older number: \(error). Fix the cause and build again.")
    }
  }
  // Xcode rejects a phase whose outputs are all also its inputs ("mutable output but no other virtual output node").
  let record = try URL(fileURLWithPath: setting("DERIVED_FILE_DIR")).appendingPathComponent("number-icon")
  try files.createDirectory(at: record, withIntermediateDirectories: true)
  try number.label.write(to: record.appendingPathComponent("label"), atomically: true, encoding: .utf8)
}

do {
  try numberBuild()
} catch {
  print("warning: number-icon: did not finish, so the build may show no number: \(error)")
}
