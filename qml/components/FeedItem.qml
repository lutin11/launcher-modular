import QtQuick 2.12
import Lomiri.Components 1.3
import QtQuick.Controls 2.2 as QControls

ListItem {
	height: visible ?  __listItemLayout.height + units.gu(1) : 0;

	ListItemLayout {
		id:__listItemLayout
		title.text:(titleText ? String(titleText).replace(/<[^>]+>/g,'') : "")
		title.color: launchermodular.settings.textColor
		title.wrapMode:Text.WordWrap
		// The title comes straight from a remote feed: plain text only, so a
		// feed cannot inject markup or misleading links (the summary is
		// cleaned the same way).
		title.textFormat:Text.PlainText
		subtitle.text:{return (new Date(updated)).toDateString()}
		subtitle.color: "#AEA79F"
		summary.text:description.replace(/<[^>]+>/g,'')
		summary.textFormat:Text.PlainText
		summary.wrapMode:Text.WordWrap
		summary.color: "#AEA79F"

		// The logo and the channel name are two ways of marking the same feed,
		// so exactly one of them is shown. Hiding the unused one is done with
		// visible, never with a height of 0: a Text does not clip itself, so a
		// collapsed box left the channel name painted over the row, truncated
		// at the left edge of the window.
		Image {
			id:imgIcon
			height:units.gu(3)
			width:height
			cache:true
			sourceSize.width:width
			SlotsLayout.position: SlotsLayout.Trailing;
			source:imageUrl ? imageUrl : (chImageUrl ? chImageUrl : "" )
			asynchronous:true
			visible: !!(imageUrl || chImageUrl)
		}

		Label {
			id:txtIcon
			height:units.gu(3)
			width: units.gu(5)
			text: channel
			color: "#ffffff"

			horizontalAlignment: Text.AlignHCenter
			verticalAlignment: Text.AlignVCenter
			minimumPixelSize:units.gu(1);
			wrapMode:Text.WordWrap
			fontSizeMode: Text.Fit
			SlotsLayout.position: SlotsLayout.Trailing;
			visible: !imgIcon.visible
		}
	}
}

