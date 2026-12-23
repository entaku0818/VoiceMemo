import Foundation

struct PaywallPlan {
    let name: String
    let price: String
    let amount: Decimal?
    let currency: String?

    // Compare verified annual and monthly base prices, never display strings.
    func savings(over monthly: PaywallPlan?) -> Int? {
        guard let currency, currency.count == 3, currency == monthly?.currency,
              let year = amount, let month = monthly?.amount, year > 0, month > 0,
              year < month * 12 else { return nil }
        let total = month * 12
        var rate = (total - year) * 100 / total
        var rounded = Decimal.zero
        NSDecimalRound(&rounded, &rate, 0, .down)
        let percent = NSDecimalNumber(decimal: rounded).intValue
        return (1...99).contains(percent) ? percent : nil
    }
}
