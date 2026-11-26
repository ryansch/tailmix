import Foundation
import Testing
@testable import TailmixKit

@Suite struct ModelsTests {
    @Test func testDecodesStatus() throws {
        let status = try JSONDecoder().decode(Status.self, from: Data(Fixtures.status.utf8))
        #expect(status.state == "up")
        #expect(status.profiles.map(\.name) == ["home", "work", "lab"])
        #expect(status.profiles[0].peerCount == 3)
        #expect(status.profiles[0].selfDNSName == "mac.home.ts.net.")
        #expect(!status.profiles[1].enabled)
        #expect(status.profiles[2].authURL == "https://login.example/a")
        #expect(status.profiles[2].lastError == "boom")
    }

    @Test func testDecodesExitNodes() throws {
        let nodes = try JSONDecoder().decode(ExitNodes.self, from: Data(Fixtures.exitNodes.utf8))
        #expect(nodes.selected?.nodeID == "nGW")
        #expect(nodes.selected?.state == "installed")
        #expect(nodes.available.count == 2)
        #expect(nodes.available[1].location?.city == "Berlin")
        #expect(nodes.available[1].location?.priority == 50)
        #expect(nodes.available[0].location == nil)
    }

    @Test func testDecodesEmptyExitNodes() throws {
        let nodes = try JSONDecoder().decode(ExitNodes.self, from: Data("{}".utf8))
        #expect(nodes.selected == nil)
        #expect(nodes.available == [])
    }

    @Test func testDecodesOperatorAndError() throws {
        #expect(try JSONDecoder().decode(Operators.self, from: Data(Fixtures.operators.utf8)) == Operators(operators: ["alice", "group:admin"]))
        #expect(try JSONDecoder().decode(Operators.self, from: Data("{}".utf8)) == Operators())
        let body = try JSONSerialization.jsonObject(with: ControlClient.addOperatorBody("uid:501")) as? [String: [String]]
        #expect(body == ["add": ["uid:501"]])
        let command = try ControlClient(socketDirectory: "/var/run/it's").addOperatorShellCommand("uid:501")
        #expect(command == #"'/usr/bin/curl' '--silent' '--show-error' '--fail-with-body' '--unix-socket' '/var/run/it'\''s/tailmixd.sock' '-X' 'PATCH' '-H' 'Content-Type: application/json' '--data' '{"add":["uid:501"]}' 'http://local/v1/operators'"#)
        let error = try JSONDecoder().decode(APIError.self, from: Data(Fixtures.permissionDenied.utf8))
        #expect(error.isPermissionDenied)
    }
}
