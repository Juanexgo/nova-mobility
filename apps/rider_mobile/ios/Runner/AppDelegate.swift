import ActivityKit
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var liveActivityChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "nova.live_activity",
      binaryMessenger: engineBridge.applicationRegistrar.messenger())
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result: result)
    }
    liveActivityChannel = channel
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard #available(iOS 16.2, *) else {
      result(FlutterError(code: "unsupported", message: "Live Activities require iOS 16.2+", details: nil))
      return
    }
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "start": start(args, result: result)
    case "update": update(args, result: result)
    case "end": end(args, result: result)
    default: result(FlutterMethodNotImplemented)
    }
  }

  @available(iOS 16.2, *)
  private func contentState(_ args: [String: Any]) -> TripActivityAttributes.ContentState {
    TripActivityAttributes.ContentState(
      status: args["status"] as? String ?? "En viaje",
      instruction: args["instruction"] as? String ?? "Continúa por la ruta",
      remainingKilometers: args["remainingKilometers"] as? Double ?? 0,
      remainingMinutes: args["remainingMinutes"] as? Int ?? 0,
      driverName: args["driverName"] as? String ?? "Conductor de prueba")
  }

  @available(iOS 16.2, *)
  private func start(_ args: [String: Any], result: @escaping FlutterResult) {
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      result(FlutterError(code: "disabled", message: "Live Activities are disabled on this device", details: nil))
      return
    }
    let attributes = TripActivityAttributes(
      tripID: args["tripID"] as? String ?? UUID().uuidString,
      origin: args["origin"] as? String ?? "Origen",
      destination: args["destination"] as? String ?? "Destino")
    do {
      let activity = try Activity<TripActivityAttributes>.request(
        attributes: attributes,
        content: .init(state: contentState(args), staleDate: nil),
        pushType: nil)
      result(activity.id)
    } catch {
      result(FlutterError(code: "start_failed", message: error.localizedDescription, details: nil))
    }
  }

  @available(iOS 16.2, *)
  private func activity(for tripID: String) -> Activity<TripActivityAttributes>? {
    Activity<TripActivityAttributes>.activities.first { $0.attributes.tripID == tripID }
  }

  @available(iOS 16.2, *)
  private func update(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let tripID = args["tripID"] as? String, let activity = activity(for: tripID) else {
      result(FlutterError(code: "not_found", message: "No active Live Activity for this trip", details: nil))
      return
    }
    let state = contentState(args)
    Task {
      await activity.update(.init(state: state, staleDate: nil))
      DispatchQueue.main.async { result(true) }
    }
  }

  @available(iOS 16.2, *)
  private func end(_ args: [String: Any], result: @escaping FlutterResult) {
    guard let tripID = args["tripID"] as? String else {
      result(FlutterError(code: "bad_args", message: "tripID required", details: nil))
      return
    }
    Task {
      for activity in Activity<TripActivityAttributes>.activities
      where activity.attributes.tripID == tripID {
        await activity.end(nil, dismissalPolicy: .immediate)
      }
      DispatchQueue.main.async { result(true) }
    }
  }
}
