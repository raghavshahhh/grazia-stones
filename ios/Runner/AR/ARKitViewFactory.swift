//  ARKitViewFactory.swift
//  GraziaStones
//
//  Factory for creating ARSCNView platform views for Flutter.

import Flutter
import ARKit
import SceneKit

class ARKitViewFactory: NSObject, FlutterPlatformViewFactory {
    private let arKitManager = ARKitManager.shared
    
    func create(
        withFrame frame: CGRect,
        viewIdentifier viewId: Int64,
        arguments args: Any?
    ) -> FlutterPlatformView {
        return ARKitPlatformView(frame: frame, viewId: viewId, manager: arKitManager)
    }
    
    public func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
        return FlutterStandardMessageCodec.sharedInstance()
    }
}

/// Holds the shared ARSCNView and sizes it to its own bounds on every layout. The view used to sit straight in
/// Flutter's platform-view slot with flexible autoresizing; reused across sessions and first laid out at zero
/// size, it was once scaled to 56128 px wide and SceneKit aborted allocating that render target (2026-10-30).
private final class ARKitContainerView: UIView {
    let sceneView: ARSCNView
    init(frame: CGRect, sceneView: ARSCNView) {
        self.sceneView = sceneView
        super.init(frame: frame)
        sceneView.removeFromSuperview()
        sceneView.autoresizingMask = []
        sceneView.frame = bounds
        addSubview(sceneView)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
    // One ARSCNView is shared by every AR screen. Take it only when the current holder is off screen:
    // stealing from an on-screen holder made two containers re-take it from each other on every layout
    // (route transition with two AR screens alive), which hung the main thread -> 0x8BADF00D watchdog kill.
    private func claimSceneViewIfFree() {
        guard window != nil, sceneView.superview !== self else { return }
        if let holder = sceneView.superview, holder.window != nil { return }
        addSubview(sceneView)
    }
    private static let released = Notification.Name("GraziaARSceneViewReleased")
    private var releaseObserver: NSObjectProtocol?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            // Leaving the screen while holding the view: let an AR screen still on screen take it back.
            if sceneView.superview === self { NotificationCenter.default.post(name: Self.released, object: nil) }
            if let o = releaseObserver { NotificationCenter.default.removeObserver(o); releaseObserver = nil }
            return
        }
        if releaseObserver == nil {
            releaseObserver = NotificationCenter.default.addObserver(forName: Self.released, object: nil, queue: .main) {
                [weak self] _ in self?.claimSceneViewIfFree(); self?.setNeedsLayout()
            }
        }
        claimSceneViewIfFree()
        setNeedsLayout()
    }
    deinit { if let o = releaseObserver { NotificationCenter.default.removeObserver(o) } }
    override func layoutSubviews() {
        super.layoutSubviews()
        claimSceneViewIfFree()
        if sceneView.superview === self, sceneView.frame != bounds { sceneView.frame = bounds }
    }
}

class ARKitPlatformView: NSObject, FlutterPlatformView {
    private let container: ARKitContainerView
    private let manager: ARKitManager
    
    init(frame: CGRect, viewId: Int64, manager: ARKitManager) {
        self.manager = manager
        self.container = ARKitContainerView(frame: frame, sceneView: manager.sceneView)
        super.init()
    }
    
    func view() -> UIView {
        return container
    }
}