import Foundation
import AppUpdaterCore

// AppUpdaterHelper — BUILT-DORMANT privileged helper executable (T18).
//
// Per docs/threat-model/PRIVILEGED-HELPER-REVIEW.md §6 ("PROCEED — build
// dormant"), this executable builds and speaks the versioned HelperRequest /
// HelperResponse contract, but NEVER executes installer(8), never registers
// with SMAppService, and never touches the filesystem. Activation is gated by
// HelperActivationGate and frozen pending Developer ID enrollment; the shipped
// privileged path remains the staged owner-command flow.

func emit(_ response: HelperResponse) {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    if let data = try? encoder.encode(response) {
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([0x0A]))
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.contains("--version") {
    print("AppUpdaterHelper protocol \(HelperProtocol.protocolVersion) (built dormant)")
    exit(0)
}

let input = FileHandle.standardInput.readDataToEndOfFile()
guard let request = try? JSONDecoder().decode(HelperRequest.self, from: input) else {
    let response = HelperResponse(
        requestID: UUID(),
        protocolVersion: HelperProtocol.protocolVersion,
        succeeded: false,
        failureDetail: "invalid HelperRequest JSON — refusing",
        completedAt: Date())
    emit(response)
    exit(2)
}

let validation = request.validate()
let detail: String
if let validation {
    detail = "request validation refused: \(validation)"
} else {
    detail = "helper is built dormant — activation requires Developer ID enrollment and an allowed HelperActivationGate decision; no installer was executed"
}
let response = HelperResponse(
    requestID: request.requestID,
    protocolVersion: HelperProtocol.protocolVersion,
    succeeded: false,
    failureDetail: detail,
    completedAt: Date())
emit(response)
exit(2)
