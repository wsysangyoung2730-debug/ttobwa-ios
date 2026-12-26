import ContactsUI
import SwiftUI

struct SingleContactPicker: UIViewControllerRepresentable {
    let completion: (ContactSelection?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(completion: completion) }

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.predicateForSelectionOfContact = NSPredicate(value: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: CNContactPickerViewController, context: Context) {}

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let completion: (ContactSelection?) -> Void

        init(completion: @escaping (ContactSelection?) -> Void) {
            self.completion = completion
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            completion(nil)
        }

        // Implement only the singular delegate. The system grants access to this selection only.
        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let descriptor = CNContactFormatter.descriptorForRequiredKeys(for: .fullName)
            let name: String
            if contact.areKeysAvailable([descriptor]) {
                name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            } else {
                let family = contact.isKeyAvailable(CNContactFamilyNameKey) ? contact.familyName : ""
                let given = contact.isKeyAvailable(CNContactGivenNameKey) ? contact.givenName : ""
                name = family + given
            }
            let phones = contact.isKeyAvailable(CNContactPhoneNumbersKey)
                ? contact.phoneNumbers.map { $0.value.stringValue } : []
            completion(ContactSelection(
                name: name,
                organization: contact.isKeyAvailable(CNContactOrganizationNameKey) ? contact.organizationName : "",
                phones: phones,
                birthday: contact.isKeyAvailable(CNContactBirthdayKey) ? contact.birthday : nil,
                hasAlternateBirthday: contact.isKeyAvailable(CNContactNonGregorianBirthdayKey)
                    && contact.nonGregorianBirthday != nil
            ))
        }
    }
}
