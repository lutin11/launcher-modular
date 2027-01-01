import QtQuick 2.12

// The parsed articles shown by Rss.qml, in the order the feeds answered.
//
// This file used to carry a sorting algorithm: about eighty lines scaling a
// value into an index array, then rebuilding the model. It read
// appSettings.mainFeedSortField to know which field to sort on — and no
// Settings block ever declared that property, so getValue() answered false for
// every row, maxs - mins was 0, and sort() returned before reaching its
// clear(). The sort had never sorted. The maintainer chose to delete the
// mechanism rather than declare the field and expose a control nobody had
// asked for (27 December, task 5bis.10); docs/KNOWN_ISSUES.md §2.20 records
// how that was established, and the removed property is in the write map of
// design §8.5.
//
// dynamicRoles stays: rows are appended from objects built by the parser
// worker, whose roles are not known here.
ListModel {
    dynamicRoles: true
}
