import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum TemporaryExportFileManager {
  static func write(
    text: String,
    baseFilename: String,
    pathExtension: String
  ) throws -> URL {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("TwilightExports", isDirectory: true)
    try FileManager.default.createDirectory(
      at: directory,
      withIntermediateDirectories: true,
      attributes: nil
    )

    let url = directory
      .appendingPathComponent(baseFilename)
      .appendingPathExtension(pathExtension)

    guard let data = text.data(using: .utf8) else {
      throw CocoaError(.fileWriteInapplicableStringEncoding)
    }

    try data.write(to: url, options: .atomic)
    return url
  }
}

enum ShareSheetPresentationError: LocalizedError {
  case noPresenter

  var errorDescription: String? {
    switch self {
    case .noPresenter:
      return "Unable to open the share sheet right now."
    }
  }
}

@MainActor
enum ShareSheetPresenter {
  static func presentExportedFile(at url: URL) throws {
    guard let presenter = topViewController() else {
      throw ShareSheetPresentationError.noPresenter
    }

    let controller = UIActivityViewController(
      activityItems: [url],
      applicationActivities: nil
    )
    controller.completionWithItemsHandler = { _, _, _, _ in
      try? FileManager.default.removeItem(at: url)
    }

    if let popover = controller.popoverPresentationController {
      popover.sourceView = presenter.view
      popover.sourceRect = CGRect(
        x: presenter.view.bounds.midX,
        y: presenter.view.bounds.midY,
        width: 1,
        height: 1
      )
      popover.permittedArrowDirections = []
    }

    presenter.present(controller, animated: true)
  }

  private static func topViewController(
    from root: UIViewController? = nil
  ) -> UIViewController? {
    let rootController = root ?? keyWindow()?.rootViewController

    if let navigationController = rootController as? UINavigationController {
      return topViewController(from: navigationController.visibleViewController)
    }

    if let tabBarController = rootController as? UITabBarController {
      return topViewController(from: tabBarController.selectedViewController)
    }

    if let presented = rootController?.presentedViewController {
      return topViewController(from: presented)
    }

    return rootController
  }

  private static func keyWindow() -> UIWindow? {
    UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap(\.windows)
      .first(where: \.isKeyWindow)
  }
}

struct JSONDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }

  var text: String

  init(text: String) {
    self.text = text
  }

  init(configuration: ReadConfiguration) throws {
    if let data = configuration.file.regularFileContents,
      let string = String(data: data, encoding: .utf8)
    {
      self.text = string
    } else {
      self.text = ""
    }
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    let data = text.data(using: .utf8) ?? Data()
    return .init(regularFileWithContents: data)
  }
}

struct CSVDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.commaSeparatedText] }

  var text: String

  init(text: String) {
    self.text = text
  }

  init(configuration: ReadConfiguration) throws {
    if let data = configuration.file.regularFileContents,
      let string = String(data: data, encoding: .utf8)
    {
      self.text = string
    } else {
      self.text = ""
    }
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    let data = text.data(using: .utf8) ?? Data()
    return .init(regularFileWithContents: data)
  }
}

struct MarkdownDocument: FileDocument {
  static var readableContentTypes: [UTType] { [.init(filenameExtension: "md") ?? .plainText] }

  var text: String

  init(text: String) {
    self.text = text
  }

  init(configuration: ReadConfiguration) throws {
    if let data = configuration.file.regularFileContents,
      let string = String(data: data, encoding: .utf8)
    {
      self.text = string
    } else {
      self.text = ""
    }
  }

  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    let data = text.data(using: .utf8) ?? Data()
    return .init(regularFileWithContents: data)
  }
}
