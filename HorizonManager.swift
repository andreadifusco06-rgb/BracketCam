
import Foundation
import CoreMotion
import AVFoundation
import Combine

@MainActor
final class HorizonManager: ObservableObject {

    @Published var roll: Double = 0
    @Published var tilt: Double = 0
    @Published var isLevel = false
    @Published var isFlat = false

    // Quarti di giro del telefono: 0 verticale, 1 e -1 orizzontale
    @Published var quarter = 0

    var captureOrientation: AVCaptureVideoOrientation {
        switch quarter {
        case 1: return .landscapeRight
        case -1: return .landscapeLeft
        case 2, -2: return .portraitUpsideDown
        default: return .portrait
        }
    }

    // Gravità filtrata, per ignorare i tremolii della mano
    private var smoothX: Double = 0
    private var smoothY: Double = -1

    // Più basso = livella più stabile ma più lenta
    private let smoothing = 0.12

    private func update(x rawX: Double, y rawY: Double) {
        smoothX += smoothing * (rawX - smoothX)
        smoothY += smoothing * (rawY - smoothY)

        let x = smoothX
        let y = smoothY

        // Telefono quasi in piano: si mantiene l'ultimo orientamento
        guard (x * x + y * y).squareRoot() > 0.45 else {
            isFlat = true
            isLevel = false
            return
        }

        isFlat = false

        let angle = -atan2(x, -y)
        let step = Double.pi / 2

        // Cambia orientamento solo oltre i 55 gradi, per evitare sfarfallii
        let offset = remainder(angle - Double(quarter) * step, 2 * .pi)
        if abs(offset) > 55 * .pi / 180 {
            quarter = Int((angle / step).rounded())
        }

        let deviation = remainder(angle, step)

        // Diventa verde entro 1,5 gradi e lo resta fino a 2,5
        let tolerance = (isLevel ? 2.5 : 1.5) * .pi / 180
        isLevel = abs(deviation) < tolerance

        // Quando è in bolla la linea si ferma perfettamente dritta
        tilt = isLevel ? 0 : deviation
        roll = isLevel ? angle - deviation : angle
    }

    private let motionManager = CMMotionManager()
    private let updateInterval = 1.0 / 30.0

    func start() {
        guard motionManager.isDeviceMotionAvailable else {
            return
        }

        guard !motionManager.isDeviceMotionActive else {
            return
        }

        motionManager.deviceMotionUpdateInterval = updateInterval

        motionManager.startDeviceMotionUpdates(
            using: .xArbitraryCorrectedZVertical,
            to: .main
        ) { [weak self] motion, error in

            guard let motion, error == nil else {
                return
            }

            let x = motion.gravity.x
            let y = motion.gravity.y

            Task { @MainActor in
                self?.update(x: x, y: y)
            }
        }
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
    }
}
