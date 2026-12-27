#include <QtGlobal>
#include <QDebug>
#include "contacthelper.h"


// Use the QtContacts namespace
using namespace QtContacts;

namespace {
// The traces of getContactById() print a contact identifier and, when the
// lookup succeeds, the first and last name of that contact. That is personal
// data: it has no place in a release journal, which any reader of the app logs
// — or any bug report the user files — would carry away. Same rule and same
// switch as Terminalaccess (SECU.md §S8): a debug build, or an explicit
// LAUNCHERMODULAR_DEBUG=1.
bool verboseLogs()
{
#ifdef QT_DEBUG
    return true;
#else
    static const bool enabled = qEnvironmentVariableIsSet("LAUNCHERMODULAR_DEBUG");
    return enabled;
#endif
}
} // namespace

ContactHelper::ContactHelper(QObject *parent)
    : QObject(parent), manager("galera") {
}

QVariantMap ContactHelper::getContactById(const QString &contactIdString) {
    const bool verbose = verboseLogs();
    if (verbose)
        qDebug() << "Receive contactId:" << contactIdString;
    QVariantMap contactMap;

    // Convert the contactIdString into a QContactId object
    QContactId contactId = QContactId::fromString(contactIdString);
    if (verbose)
        qDebug() << "The first contactId:" << contactId;
    // Wrap the contactId in a QList and fetch the contact
    QList<QContactId> contactIds = { contactId };
    QList<QContact> contacts = manager.contacts(contactIds);

    if (!contacts.isEmpty()) {
        QContact contact = contacts.first();

        // Retrieve contact's name (if available)
        QContactName contactName = contact.detail<QContactName>();
        QString firstName = contactName.firstName();
        QString lastName = contactName.lastName();

        // Populate contactMap with details to return to QML
        contactMap["firstName"] = firstName;
        contactMap["lastName"] = lastName;

        if (verbose)
            qDebug() << "Contact map to return:" << contactMap;
    } else {
        if (verbose)
            qDebug() << "No contact found for this ID.";
    }

    return contactMap;  // Empty map if contact not found
}
