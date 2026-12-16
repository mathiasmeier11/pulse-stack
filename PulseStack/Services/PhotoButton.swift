import PhotosUI
import SwiftUI

/// Bouton « appareil photo ou photothèque ».
struct PhotoButton<Content: View>: View {
    var onImage: (UIImage) -> Void
    @ViewBuilder var label: () -> Content
    @State private var choosing = false
    @State private var camera = false
    @State private var library = false
    @State private var item: PhotosPickerItem?

    var body: some View {
        Button { choosing = true } label: { label() }
            .confirmationDialog("Photo", isPresented: $choosing) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Prendre une photo") { camera = true } }
                Button("Choisir dans Photos") { library = true }
            }
            .photosPicker(isPresented: $library, selection: $item, matching: .images)
            .onChange(of: item) { _, new in
                guard let new else { return }
                Task {
                    if let data = try? await new.loadTransferable(type: Data.self), let image = UIImage(data: data) { onImage(image) }
                    item = nil
                }
            }
            .fullScreenCover(isPresented: $camera) { CameraView(onImage: onImage).ignoresSafeArea() }
    }
}

private struct CameraView: UIViewControllerRepresentable {
    var onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraView
        init(_ parent: CameraView) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
