#ifndef XMLTVCORE_H
#define XMLTVCORE_H

#include <QByteArray>
#include <QPair>
#include <QString>

// Pure XMLTV helpers of the XmltvHelper plugin, free of network and QObject
// state so that tests/xmltvhelper can compile and exercise them directly.
namespace XmltvCore {

// Returns the XML text of a guide body served as plain XML, gzip or zip
// (single .xml entry). On failure the returned array is empty and error
// carries the reason.
QByteArray decompressXml(const QByteArray &data, QString *error);

// Removes a leading <!DOCTYPE …> declaration (within the first 4 Ko), which
// would make XmlListModel (QPatternist) try to fetch an external DTD and
// fail. See the comment in xmltvcore.cpp.
QByteArray stripExternalDoctype(const QByteArray &xml);

// XMLTV timestamp "YYYYMMDDHHMMSS[.fff][ +HHMM]" to epoch milliseconds;
// returns 0 when the value cannot be read. Wall-clock time without an
// offset is read as UTC.
qint64 parseXmltvTimeMs(const QString &value);

// Streaming filter: keeps the root element and every <channel>, but only
// the <programme> elements overlapping [startMs, endMs]. Returns
// { true, file url } or { false, message }. Safe to run off the GUI thread.
QPair<bool, QString> filterXmlWindow(const QString &inPath, const QString &outPath,
                                     qint64 startMs, qint64 endMs);

} // namespace XmltvCore

#endif // XMLTVCORE_H
