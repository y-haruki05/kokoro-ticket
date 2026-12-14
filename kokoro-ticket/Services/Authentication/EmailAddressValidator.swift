import Foundation

enum EmailAddressValidator {
    static func normalized(_ email: String) throws -> String {
        let normalized = email
            .precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else {
            throw AppError.emailRequired
        }

        guard
            !normalized.unicodeScalars.contains(where: {
                CharacterSet.whitespacesAndNewlines.contains($0)
                    || CharacterSet.controlCharacters.contains($0)
                    || CharacterSet.illegalCharacters.contains($0)
                    || $0.properties.generalCategory == .format
            }),
            normalized.filter({ $0 == "@" }).count == 1
        else {
            throw AppError.invalidEmail
        }

        let components = normalized.split(
            separator: "@",
            maxSplits: 1,
            omittingEmptySubsequences: false
        )
        guard
            components.count == 2,
            !components[0].isEmpty,
            let domain = components.last,
            domain.contains("."),
            !domain.hasPrefix("."),
            !domain.hasSuffix(".")
        else {
            throw AppError.invalidEmail
        }

        let local = String(components[0])
        let allowedLocalCharacters = CharacterSet.alphanumerics.union(
            CharacterSet(charactersIn: ".!#$%&'*+-/=?^_`{|}~")
        )
        let domainLabels = domain.split(separator: ".", omittingEmptySubsequences: false)
        guard
            !local.hasPrefix("."), !local.hasSuffix("."), !local.contains(".."),
            local.unicodeScalars.allSatisfy({ allowedLocalCharacters.contains($0) }),
            domainLabels.allSatisfy({ label in
                !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
                    && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
            })
        else {
            throw AppError.invalidEmail
        }

        return normalized
    }
}
