import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var exportChannel: FlutterMethodChannel?
  private var exportResult: FlutterResult?
  private var exportTemporaryDirectory: URL?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "countdown_days/export",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleExportCall(call, result: result)
    }
    exportChannel = channel
  }

  private func handleExportCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "saveFile" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard exportResult == nil else {
      result(
        FlutterError(
          code: "export_active",
          message: "Another export is already waiting for a save location",
          details: nil
        )
      )
      return
    }
    guard
      let arguments = call.arguments as? [String: Any],
      let rawName = arguments["suggestedName"] as? String,
      let typedData = arguments["bytes"] as? FlutterStandardTypedData
    else {
      result(
        FlutterError(
          code: "invalid_arguments",
          message: "suggestedName and bytes are required",
          details: nil
        )
      )
      return
    }
    let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), !name.contains("\0") else {
      result(
        FlutterError(
          code: "invalid_arguments",
          message: "suggestedName is not a valid file name",
          details: nil
        )
      )
      return
    }
    let temporaryDirectory = FileManager.default.temporaryDirectory
      .appendingPathComponent("countdown-export-\(UUID().uuidString)", isDirectory: true)
    do {
      try FileManager.default.createDirectory(
        at: temporaryDirectory,
        withIntermediateDirectories: true
      )
      let fileURL = temporaryDirectory.appendingPathComponent(name)
      try typedData.data.write(to: fileURL, options: .atomic)
      DispatchQueue.main.async { [weak self] in
        guard let self = self else {
          try? FileManager.default.removeItem(at: temporaryDirectory)
          result(
            FlutterError(
              code: "export_failed",
              message: "The export host is no longer available",
              details: nil
            )
          )
          return
        }
        guard let presenter = self.topPresenter() else {
          try? FileManager.default.removeItem(at: temporaryDirectory)
          result(
            FlutterError(
              code: "export_failed",
              message: "Unable to find a view controller for the save panel",
              details: nil
            )
          )
          return
        }
        self.exportResult = result
        self.exportTemporaryDirectory = temporaryDirectory
        let picker = UIDocumentPickerViewController(forExporting: [fileURL], asCopy: true)
        picker.delegate = self
        presenter.present(picker, animated: true)
      }
    } catch {
      try? FileManager.default.removeItem(at: temporaryDirectory)
      result(
        FlutterError(
          code: "export_failed",
          message: error.localizedDescription,
          details: nil
        )
      )
    }
  }

  func documentPicker(
    _ controller: UIDocumentPickerViewController,
    didPickDocumentsAt urls: [URL]
  ) {
    finishExport(result: "系统“文件”应用")
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    finishExport(result: nil)
  }

  private func finishExport(result: Any?) {
    let callback = exportResult
    exportResult = nil
    if let directory = exportTemporaryDirectory {
      try? FileManager.default.removeItem(at: directory)
    }
    exportTemporaryDirectory = nil
    callback?(result)
  }

  private func topPresenter() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let window =
      scenes.flatMap { $0.windows }.first(where: { $0.isKeyWindow })
      ?? scenes.first?.windows.first
    var controller = window?.rootViewController
    while let presented = controller?.presentedViewController {
      controller = presented
    }
    return controller
  }
}
