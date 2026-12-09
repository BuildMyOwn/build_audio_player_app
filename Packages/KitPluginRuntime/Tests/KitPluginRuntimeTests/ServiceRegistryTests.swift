import Testing
@testable import KitPluginRuntime

/// 登记表按**契约类型**存取：注册方写具体实现，使用方只认协议。
@MainActor
struct ServiceRegistryTests {
    private protocol Greeting: AnyObject {
        var text: String { get }
    }

    private final class ChineseGreeting: Greeting {
        let text = "你好"
    }

    private final class EnglishGreeting: Greeting {
        let text = "Hello"
    }

    @Test func resolvesByContractType() throws {
        let registry = ServiceRegistry()
        registry.register(ChineseGreeting(), as: Greeting.self)

        let resolved = try registry.require(Greeting.self)
        #expect(resolved.text == "你好")
    }

    @Test func laterRegistrationReplacesEarlierOne() throws {
        let registry = ServiceRegistry()
        registry.register(ChineseGreeting(), as: Greeting.self)
        registry.register(EnglishGreeting(), as: Greeting.self)

        #expect(try registry.require(Greeting.self).text == "Hello")
    }

    @Test func requireThrowsWhenServiceIsMissing() {
        let registry = ServiceRegistry()

        #expect(throws: PluginError.missingService("Greeting")) {
            _ = try registry.require(Greeting.self)
        }
    }

    @Test func resolveReturnsNilInsteadOfThrowing() {
        let registry = ServiceRegistry()

        #expect(registry.resolve(Greeting.self) == nil)
        #expect(registry.contains(Greeting.self) == false)
    }

    @Test func unregisterRemovesTheCapability() {
        let registry = ServiceRegistry()
        registry.register(ChineseGreeting(), as: Greeting.self)

        registry.unregister(Greeting.self)

        #expect(registry.contains(Greeting.self) == false)
    }

    @Test func concreteTypeRegistrationIsSeparateFromContractRegistration() throws {
        let registry = ServiceRegistry()
        registry.register(ChineseGreeting(), as: Greeting.self)

        // 按具体类型查不到：登记表认的是注册时声明的那个类型。
        #expect(registry.contains(ChineseGreeting.self) == false)
    }
}
