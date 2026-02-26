import Testing
import Foundation
@testable import LegadoKit

@Suite("RuleAnalyzer Tests")
struct RuleAnalyzerTests {

    @Test func splitByAnd() {
        let analyzer = RuleAnalyzer("div.item@text&&a@href")
        let rules = analyzer.splitRule("&&")
        #expect(rules == ["div.item@text", "a@href"])
        #expect(analyzer.elementsType == "&&")
    }

    @Test func splitByOr() {
        let analyzer = RuleAnalyzer("$.list[*]||$.data[*]")
        let rules = analyzer.splitRule("||")
        #expect(rules == ["$.list[*]", "$.data[*]"])
        #expect(analyzer.elementsType == "||")
    }

    @Test func splitByPercent() {
        let analyzer = RuleAnalyzer("div.item%%a.title%%a@href")
        let rules = analyzer.splitRule("%%")
        #expect(rules == ["div.item", "a.title", "a@href"])
    }

    @Test func splitMultipleDelimiters() {
        let analyzer = RuleAnalyzer("rule1&&rule2||rule3")
        let rules = analyzer.splitRule("&&", "||")
        #expect(rules.count == 3)
        #expect(rules[0] == "rule1")
    }

    @Test func noSplit() {
        let analyzer = RuleAnalyzer("div.item@text")
        let rules = analyzer.splitRule("&&")
        #expect(rules == ["div.item@text"])
    }

    @Test func balancedBrackets() {
        let analyzer = RuleAnalyzer("$.data[?(@.type==1)]&&$.name")
        let rules = analyzer.splitRule("&&")
        #expect(rules.count == 2)
        #expect(rules[0] == "$.data[?(@.type==1)]")
        #expect(rules[1] == "$.name")
    }

    @Test func consumeTo() {
        let analyzer = RuleAnalyzer("hello world")
        let found = analyzer.consumeTo("world")
        #expect(found == true)
        #expect(analyzer.pos == 6)
    }

    @Test func consumeToNotFound() {
        let analyzer = RuleAnalyzer("hello")
        let found = analyzer.consumeTo("xyz")
        #expect(found == false)
    }
}

@Suite("SourceRule Mode Detection Tests")
struct SourceRuleModeTests {

    @Test func defaultModeIsCSS() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("div.item@text")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .css)
    }

    @Test func xpathPrefix() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("@XPath://div[@class='item']")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .xPath)
    }

    @Test func jsonPrefix() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("@Json:$.data[*]")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .json)
    }

    @Test func jsonAutoDetectDollar() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("$.data.name")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .json)
    }

    @Test func jsonAutoDetectBracket() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("$[0].name")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .json)
    }

    @Test func xpathAutoDetectSlash() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("//div[@class='item']")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .xPath)
    }

    @Test func jsBlock() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("<js>result</js>")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .js)
        #expect(rules[0].rule == "result")
    }

    @Test func jsInline() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("@js:result.replace('a','b')")
        #expect(rules.count == 1)
        #expect(rules[0].mode == .js)
    }

    @Test func mixedCssAndJs() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule("div.content@html@js:result.trim()")
        #expect(rules.count == 2)
        #expect(rules[0].mode == .css)
        #expect(rules[1].mode == .js)
    }

    @Test func regexModeWithColon() {
        let rule = AnalyzeRule()
        let rules = rule.splitSourceRule(":pattern(.*?)end", allInOne: true)
        #expect(rules.count == 1)
        #expect(rules[0].mode == .regex)
    }

    @Test func jsonContentAutoDetect() {
        let rule = AnalyzeRule()
        rule.setContent("{\"name\":\"test\"}")
        let rules = rule.splitSourceRule("name")
        // When content is JSON, default mode should be json
        #expect(rules[0].mode == .json)
    }
}
