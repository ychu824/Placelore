import SwiftUI
import SwiftData

struct ContentView: View {
    @EnvironmentObject var trackingViewModel: TrackingViewModel
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var quickCapture: QuickCaptureViewModel
    @EnvironmentObject var capture: CaptureRequester
    @StateObject private var router = TabRouter()

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if router.visited.contains(tab) {
                    TabRoot(popRequest: router.popRequests[tab, default: 0]) {
                        TabContent(tab: tab)
                    }
                    .keptAlive(shown: tab == router.selection)
                    .zIndex(tab == router.selection ? 1 : 0)
                }
            }
        }
        .overlay {
            GeometryReader { proxy in
                let homeIndicator = proxy.safeAreaInsets.bottom
                let lift: CGFloat = homeIndicator == 0 ? 8 : 0
                FloatingTabBar(
                    selection: router.selection,
                    onTap: { router.tap($0) },
                    onCapture: { Task { await capture.request() } }
                )
                .padding(.bottom, lift)
                .background(alignment: .bottom) {
                    TabBarScrim()
                        .frame(height: FloatingTabBar.height + lift + 32 + homeIndicator)
                        .offset(y: homeIndicator)
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .tint(.accentColor)
        .fullScreenCover(isPresented: $quickCapture.showCamera) {
            CameraPickerView(
                onCaptured: { image, exif in
                    quickCapture.showCamera = false
                    quickCapture.photoCaptured(image: image, exifLocation: exif)
                },
                onCancelled: {
                    quickCapture.showCamera = false
                    quickCapture.cancelCapture()
                }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: Binding(
            get: { quickCapture.state == .manualPickNeeded },
            set: { newValue in
                if !newValue, quickCapture.state == .manualPickNeeded {
                    quickCapture.cancelCapture()
                }
            }
        )) {
            ManualPlacePickerView(
                nearCoordinate: quickCapture.pendingApproximateCoordinate,
                onPicked: { place in
                    if let id = quickCapture.pendingPhotoAssetId {
                        quickCapture.manualPlaceSelected(place, photoAssetId: id)
                    }
                },
                onUseCurrentLocation: {
                    if let id = quickCapture.pendingPhotoAssetId,
                       let coord = quickCapture.pendingApproximateCoordinate {
                        quickCapture.manualLocationSelected(coordinate: coord, photoAssetId: id)
                    }
                },
                onCancelled: { quickCapture.cancelCapture() }
            )
        }
        .alert("Capture failed", isPresented: Binding(
            get: { if case .error = quickCapture.state { return true } else { return false } },
            set: { if !$0 { quickCapture.cancelCapture() } }
        )) {
            Button("OK") { quickCapture.cancelCapture() }
        } message: {
            if case let .error(msg) = quickCapture.state { Text(msg) }
        }
        .overlay(alignment: .top) {
            if quickCapture.isWorkingInBackground {
                BackgroundWorkPill(state: quickCapture.state)
                    .padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .bottom) {
            if case let .done(payload) = quickCapture.state {
                QuickCaptureToast(
                    payload: payload,
                    onUndo: { quickCapture.undoNewVisit(payload) },
                    onSplit: { quickCapture.splitFromMerge(payload) },
                    onDismiss: { quickCapture.cancelCapture() }
                )
                .padding(.bottom, FloatingTabBar.height + 16)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: quickCapture.isWorkingInBackground)
        .animation(.easeInOut(duration: 0.2), value: quickCapture.state)
        .onOpenURL { url in handleDeepLink(url) }
        .alert("Camera access needed", isPresented: $capture.showCameraPermissionAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Enable Camera access in Settings → Placelore to capture photos.")
        }
        .alert("Tracking is off", isPresented: $capture.showTrackingOffAlert) {
            Button("Turn On Tracking") {
                Task { await capture.turnOnTrackingAndCapture() }
            }
            Button("Log Anyway", role: .cancel) {
                Task { await capture.captureIgnoringTracking() }
            }
        } message: {
            Text("Your location won't be tracked precisely. Turn tracking on for accurate place logging.")
        }
        .locationAccessAlert()
    }

    private func handleDeepLink(_ url: URL) {
        guard url.scheme == "placelore", url.host == "capture" else { return }
        Task { await capture.captureIgnoringTracking() }
    }
}

private struct TabContent: View {
    let tab: AppTab

    var body: some View {
        switch tab {
        case .journal: JournalView()
        case .places: PlacesView()
        case .insights: InsightsView()
        }
    }
}

private struct BackgroundWorkPill: View {
    let state: QuickCaptureViewModel.State

    private var label: String {
        switch state {
        case .savingPhoto: return String(localized: "Saving photo…")
        case .resolvingPlace: return String(localized: "Resolving place…")
        default: return ""
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(label)
                .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.regularMaterial, in: Capsule())
        .shadow(radius: 3, y: 1)
    }
}
