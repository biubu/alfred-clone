import Testing
@testable import AlfredClone

@Suite("Calculator")
struct CalculatorTests {
    @Test func basicExpressions() {
        #expect(Calculator.evaluateIfExpression("2+3*4") == 14)
        #expect(Calculator.evaluateIfExpression("(1+2)/3") == 1)
        #expect(Calculator.evaluateIfExpression("2^10") == 1024)
        #expect(Calculator.evaluateIfExpression("-3 + 5") == 2)
        #expect(Calculator.evaluateIfExpression("=1+1") == 2)
    }

    @Test func functionsAndConstants() throws {
        #expect(Calculator.evaluateIfExpression("sqrt(16)") == 4)
        let sin0 = try #require(Calculator.evaluateIfExpression("sin(0)"))
        #expect(abs(sin0) < 1e-12)
        let log1000 = try #require(Calculator.evaluateIfExpression("log(1000)"))
        #expect(abs(log1000 - 3) < 1e-9)
        #expect(Calculator.evaluateIfExpression("abs(-7)") == 7)
        let twoPi = try #require(Calculator.evaluateIfExpression("2 * pi"))
        #expect(abs(twoPi - Double.pi * 2) < 1e-12)
    }

    @Test func percent() throws {
        let tenPercent = try #require(Calculator.evaluateIfExpression("10%"))
        #expect(abs(tenPercent - 0.1) < 1e-12)
        let fifteenOf200 = try #require(Calculator.evaluateIfExpression("200 * 15%"))
        #expect(abs(fifteenOf200 - 30) < 1e-9)
    }

    @Test func nonExpressionsReturnNil() {
        #expect(Calculator.evaluateIfExpression("") == nil)
        #expect(Calculator.evaluateIfExpression("safari") == nil)
        #expect(Calculator.evaluateIfExpression("hello world") == nil)
        #expect(Calculator.evaluateIfExpression("2 +") == nil)
        #expect(Calculator.evaluateIfExpression("1/0") == nil)
        #expect(Calculator.evaluateIfExpression(String(repeating: "1+", count: 120) + "1") == nil)
    }

    @Test func format() {
        #expect(Calculator.format(1024) == "1,024")
        #expect(Calculator.format(14) == "14")
        #expect(Calculator.format(0.1) == "0.1")
        #expect(Calculator.format(-2.5) == "-2.5")
        // 极大值走科学计数法
        #expect(Calculator.format(1e20).contains("e+"))
    }
}
