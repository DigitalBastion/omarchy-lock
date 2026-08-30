import QtQuick
import QtQuick.Effects
import qs.Commons
import qs.Ui

Item {
  id: root

  property string backgroundPath: ""
  property int backgroundVersion: 0
  property bool fingerprintConfigured: false
  property bool authenticatingPassword: false
  property string failureMessage: ""
  property int failedAttempts: 0
  property bool inputEnabled: true
  property bool loadBackground: true
  property string passwordText: ""
  property bool syncingPasswordText: false
  property bool mediaAvailable: false
  property string mediaTitle: ""
  property string mediaArtist: ""
  property string mediaArtworkUrl: ""
  property bool mediaPlaying: false
  // Audio state is owned by the parent; this view only renders and requests
  // changes so the lock screen never talks directly to an audio service.
  property bool audioPanelOpen: false
  property real outputVolume: 0
  property bool outputMuted: false
  property date currentDate: new Date()
  // Empty until a destructive power action has been explicitly confirmed.
  property string confirmationAction: ""

  readonly property string placeholderText: "Enter Password"
  readonly property int fieldWidth: 381
  readonly property int fieldHeight: 67
  readonly property int outlineThickness: 3
  readonly property int outerMargin: Math.min(36, Math.max(16, Math.round(width * 0.06)))
  // Three media actions must fit their panel even on compact displays.
  readonly property int actionButtonWidth: Math.max(80, Math.min(112, Math.floor((width - outerMargin * 2 - 16) / 3)))
  readonly property int actionButtonHeight: 40
  readonly property int fieldFontSize: Math.round(Style.font.heading * 1.125)
  readonly property int passwordDotFontSize: Math.round(Style.font.heading * 1.33)
  readonly property int passwordDotLetterSpacing: Math.round(Style.font.heading * 0.19)
  // Space to keep clear on each side of the field for the fingerprint icon
  // (icon width plus a gap) so the centered dots never run under it.
  readonly property real fingerprintReserve: fingerprintConfigured ? Math.round(fingerprintIcon.implicitWidth + 12) : 0
  // Shrink the dots to fit once the password outgrows the field, so every
  // keystroke stays visible — otherwise long passwords clip with no feedback.
  readonly property real passwordDotScale: dotMetrics.advanceWidth > 0
    ? Math.min(1, (passwordInput.width - 4) / dotMetrics.advanceWidth)
    : 1
  readonly property bool showPasswordCursor: inputEnabled && !authenticatingPassword && failureMessage.length === 0
  readonly property bool errorState: failureMessage.length > 0
  readonly property var inputBorderSpec: errorState
    ? Border.surfaceSpec("lock", "border-error", Color.lock.borderError, root.outlineThickness, "border-alpha")
    : Border.surfaceSpec("lock", "border-active", Color.lock.borderActive, root.outlineThickness, "border-alpha")

  signal submitPassword(string password)
  signal passwordTextEdited(string password)
  signal clearFailureRequested()
  signal wakeRequested()
  signal backgroundClicked()
  signal previousTrackRequested()
  signal playbackToggleRequested()
  signal nextTrackRequested()
  signal audioPanelToggled()
  signal outputVolumeRequested(real volume)
  signal outputMuteToggled()
  signal powerActionRequested(string action)
  signal powerConfirmationCancelled()
  signal powerActionConfirmed(string action)
  signal powerOffRequested()
  signal rebootRequested()

  // Every secondary lock-screen action uses this treatment: an explicit icon
  // and label, one hit target, and the same surface whether it controls media
  // or ends the session.
  component LockActionButton: Rectangle {
    id: control

    required property string actionLabel
    required property string actionIcon
    required property var action

    width: root.actionButtonWidth
    height: root.actionButtonHeight
    radius: Style.cornerRadius
    color: Color.lock.background
    enabled: root.confirmationAction.length === 0
    opacity: actionArea.containsMouse || activeFocus ? 1 : 0.9
    activeFocusOnTab: true

    function trigger() {
      root.wakeRequested()
      if (action) action()
    }

    Text {
      anchors.centerIn: parent
      width: parent.width - 16
      text: control.actionIcon + "  " + control.actionLabel
      color: Color.lock.text
      font.family: Style.font.family
      font.pixelSize: Math.round(Style.font.heading * 0.62)
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
    }

    Keys.onPressed: function(event) {
      if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
        control.trigger()
        event.accepted = true
      }
    }

    MouseArea {
      id: actionArea
      anchors.fill: parent
      hoverEnabled: true
      Accessible.name: control.actionLabel
      onClicked: control.trigger()
    }
  }

  // Cache-busts the lock background by appending `?v=`. Adding a query
  // string keeps Image's loader happy while forcing it to reload when the
  // user picks a new background mid-session.
  function fileUrl(path) {
    if (!path) return ""
    var encoded = String(path).split("/").map(encodeURIComponent).join("/")
    return "file://" + encoded + "?v=" + backgroundVersion
  }

  function forcePasswordFocus() {
    if (passwordInput.enabled) passwordInput.forceActiveFocus()
  }

  function clearPassword() {
    passwordTextEdited("")
  }

  function syncPasswordText() {
    if (passwordInput.text === passwordText) return
    syncingPasswordText = true
    passwordInput.text = passwordText
    syncingPasswordText = false
  }

  function requestPowerAction(action) {
    powerActionRequested(action)
  }

  function cancelPowerConfirmation() {
    if (confirmationAction.length === 0) return
    powerConfirmationCancelled()
  }

  function confirmPowerAction() {
    var action = confirmationAction
    if (action === "shutdown" || action === "restart") powerActionConfirmed(action)
  }

  function requestOutputVolume(volume) {
    outputVolumeRequested(Math.max(0, Math.min(1, volume)))
  }

  onPasswordTextChanged: syncPasswordText()
  onConfirmationActionChanged: {
    if (confirmationAction.length === 0 && inputEnabled) Qt.callLater(forcePasswordFocus)
  }
  onInputEnabledChanged: {
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }
  Component.onCompleted: {
    syncPasswordText()
    if (inputEnabled) Qt.callLater(forcePasswordFocus)
  }

  Timer {
    interval: 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.currentDate = new Date()
  }

  // Measures the masked password at full size; passwordDotScale compares this
  // against the field width to decide how far the dots must shrink to fit.
  TextMetrics {
    id: dotMetrics
    font.family: Style.font.family
    font.pixelSize: root.passwordDotFontSize
    font.letterSpacing: root.passwordDotLetterSpacing
    text: "●".repeat(passwordInput.text.length)
  }

  Rectangle {
    anchors.fill: parent
    color: Color.background

    Image {
      id: wallpaper
      anchors.fill: parent
      source: root.loadBackground ? root.fileUrl(root.backgroundPath) : ""
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      cache: false
      sourceSize.width: width
      sourceSize.height: height
    }

    MultiEffect {
      anchors.fill: wallpaper
      source: wallpaper
      autoPaddingEnabled: false
      blurEnabled: root.loadBackground && wallpaper.status === Image.Ready
      blur: 1.0
      blurMax: 128
      blurMultiplier: 1.25
      contrast: -0.08
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      enabled: root.confirmationAction.length === 0
      onClicked: { root.wakeRequested(); root.forcePasswordFocus(); root.backgroundClicked() }
      onPositionChanged: root.wakeRequested()
    }

    // Keep the clock legible against photographic and high-chroma wallpapers
    // without coupling it to a particular theme's wallpaper palette.
    Rectangle {
      id: dateTimeBackdrop
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: parent.top
      anchors.topMargin: 36
      width: Math.max(root.fieldWidth, clock.implicitWidth + 64, dateLabel.implicitWidth + 64)
      height: clock.implicitHeight + dateLabel.implicitHeight + 28
      radius: Style.cornerRadius
      color: Qt.rgba(0, 0, 0, 0.78)
    }

    Text {
      id: clock
      anchors.horizontalCenter: dateTimeBackdrop.horizontalCenter
      anchors.top: dateTimeBackdrop.top
      anchors.topMargin: 10
      text: Qt.formatTime(root.currentDate, "HH:mm")
      color: Qt.rgba(0.98, 0.98, 0.99, 1.0)
      font.family: Style.font.family
      font.pixelSize: Math.round(Style.font.heading * 2.4)
      font.weight: Font.DemiBold
    }

    Text {
      id: dateLabel
      anchors.horizontalCenter: clock.horizontalCenter
      anchors.top: clock.bottom
      anchors.topMargin: 4
      text: Qt.formatDate(root.currentDate, "dddd, MMMM d")
      color: Qt.rgba(0.96, 0.96, 0.98, 1.0)
      font.family: Style.font.family
      font.pixelSize: Math.round(Style.font.heading * 0.78)
    }

    BorderSurface {
      id: inputField
      width: root.fieldWidth
      height: root.fieldHeight
      anchors.centerIn: parent
      color: Color.lock.background
      borderSpec: root.inputBorderSpec
      radius: Style.cornerRadius
      clip: true

      TextInput {
        id: passwordInput
        anchors.fill: parent
        anchors.topMargin: inputField.borderTop
        // Reserve the fingerprint icon's width on both sides so the centered
        // dots stay symmetric and never slide under the icon as they grow.
        anchors.rightMargin: inputField.borderRight + 18 + root.fingerprintReserve
        anchors.bottomMargin: inputField.borderBottom
        anchors.leftMargin: inputField.borderLeft + 18 + root.fingerprintReserve
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: TextInput.AlignHCenter
        focus: true
        activeFocusOnPress: true
        activeFocusOnTab: true
        clip: true
        enabled: root.inputEnabled && !root.authenticatingPassword && root.confirmationAction.length === 0
        readOnly: root.authenticatingPassword || root.confirmationAction.length > 0
        echoMode: TextInput.Password
        passwordCharacter: "\u25CF"
        passwordMaskDelay: 0
        color: Color.lock.text
        selectionColor: Color.lock.selection
        selectedTextColor: Color.lock.text
        font.family: Style.font.family
        font.pixelSize: text.length > 0 ? Math.max(1, Math.floor(root.passwordDotFontSize * root.passwordDotScale)) : root.fieldFontSize
        font.letterSpacing: text.length > 0 ? root.passwordDotLetterSpacing * root.passwordDotScale : 0
        cursorVisible: activeFocus && root.showPasswordCursor && text.length > 0
        cursorDelegate: Rectangle {
          width: 2
          color: Color.lock.text
          visible: passwordInput.cursorVisible
        }

        onTextChanged: {
          if (!root.syncingPasswordText) root.passwordTextEdited(text)
          if (text.length > 0) {
            root.wakeRequested()
          }
          if (text.length > 0 && root.failureMessage.length > 0) root.clearFailureRequested()
        }

        onAccepted: {
          var submitted = root.passwordText
          root.passwordTextEdited("")
          if (submitted.length > 0) root.submitPassword(submitted)
        }

        Keys.onPressed: function(event) {
          root.wakeRequested()
          if (event.key === Qt.Key_Escape || (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_U)) {
            root.passwordTextEdited("")
            event.accepted = true
          }
        }
      }

      Text {
        anchors.fill: passwordInput
        text: root.authenticatingPassword ? "Checking…" : (root.failureMessage.length > 0 ? root.failureMessage : root.placeholderText)
        visible: passwordInput.text.length === 0
        color: root.authenticatingPassword ? Color.lock.text : (root.failureMessage.length > 0 ? Color.lock.textError : Color.lock.placeholder)
        font.family: Style.font.family
        font.pixelSize: root.fieldFontSize
        font.italic: !root.authenticatingPassword && root.failureMessage.length > 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
      }

      // Fingerprint hint pinned inside the field's right edge when a sensor is
      // enrolled, so the user knows they can touch to unlock instead of typing.
      // Matches hyprlock, which draws its fingerprint icon in the same spot.
      Text {
        id: fingerprintIcon
        objectName: "fingerprintIndicator"
        anchors.right: parent.right
        anchors.rightMargin: inputField.borderRight + 18
        anchors.verticalCenter: parent.verticalCenter
        visible: root.fingerprintConfigured
        text: "󰈷"
        color: Color.lock.placeholder
        font.family: Style.font.family
        font.pixelSize: Math.round(root.fieldFontSize * 1.1)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
      }
    }

    // Media stays visually subordinate to unlocking. It shares the neutral
    // backdrop treatment of the clock, but lives beside the bottom actions so
    // it never competes with the password field.
    Item {
      id: mediaControls
      anchors.right: parent.right
      anchors.rightMargin: root.outerMargin
      anchors.bottom: powerActions.top
      anchors.bottomMargin: 20
      width: Math.min(root.fieldWidth, parent.width - root.outerMargin * 2)
      height: 144
      visible: root.mediaAvailable

      Rectangle {
        anchors.fill: parent
        radius: Style.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.78)
      }

      Rectangle {
        id: artworkFrame
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.top: parent.top
        anchors.topMargin: 14
        width: 72
        height: width
        radius: Math.min(Style.cornerRadius, 8)
        clip: true
        color: Qt.rgba(1, 1, 1, 0.12)
        visible: mediaArtwork.status === Image.Ready

        Image {
          id: mediaArtwork
          anchors.fill: parent
          source: root.mediaArtworkUrl
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
        }
      }

      Text {
        id: mediaTitle
        anchors.top: parent.top
        anchors.topMargin: 18
        anchors.left: artworkFrame.visible ? artworkFrame.right : parent.left
        anchors.leftMargin: artworkFrame.visible ? 14 : 18
        anchors.right: parent.right
        anchors.rightMargin: 18
        text: root.mediaTitle
        color: Qt.rgba(0.98, 0.98, 0.99, 1.0)
        font.family: Style.font.family
        font.pixelSize: Math.round(Style.font.heading * 0.76)
        font.weight: Font.DemiBold
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
      }

      Text {
        id: mediaArtist
        anchors.top: mediaTitle.bottom
        anchors.topMargin: 2
        anchors.left: mediaTitle.left
        anchors.right: mediaTitle.right
        text: root.mediaArtist
        visible: text.length > 0
        color: Qt.rgba(0.96, 0.96, 0.98, 1.0)
        font.family: Style.font.family
        font.pixelSize: Math.round(Style.font.heading * 0.6)
        horizontalAlignment: Text.AlignLeft
        elide: Text.ElideRight
      }

      Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        spacing: 8

        Repeater {
          model: [
            { label: "Previous track", icon: "󰒮", action: root.previousTrackRequested },
            { label: root.mediaPlaying ? "Pause" : "Play", icon: root.mediaPlaying ? "󰏤" : "󰐊", action: root.playbackToggleRequested },
            { label: "Next track", icon: "󰒭", action: root.nextTrackRequested }
          ]

          delegate: LockActionButton {
            required property var modelData
            actionLabel: modelData.label
            actionIcon: modelData.icon
            action: modelData.action
          }
        }
      }
    }

    // Sound belongs with the small session controls, while its details remain
    // out of the way until explicitly requested.
    // This intercepts an outside click before it reaches the lock screen's
    // background or session controls, so closing sound never triggers another
    // lock-screen action with the same click.
    MouseArea {
      anchors.fill: parent
      z: 1
      visible: root.audioPanelOpen && root.confirmationAction.length === 0
      onClicked: root.audioPanelToggled()
    }

    BorderSurface {
      id: audioPanel
      anchors.bottom: powerActions.top
      anchors.bottomMargin: 12
      x: Math.max(root.outerMargin, Math.min(parent.width - width - root.outerMargin,
        powerActions.x + audioButton.x + audioButton.width / 2 - width / 2))
      z: 3
      width: Math.min(280, parent.width - root.outerMargin * 2)
      height: audioPanelContent.implicitHeight + 32
      radius: Style.cornerRadius
      color: Qt.rgba(0, 0, 0, 0.9)
      borderSpec: Border.flat(Color.lock.border, 1)
      visible: root.audioPanelOpen && root.confirmationAction.length === 0

      // Consume clicks on the popover's non-control space. Its controls are
      // painted above this area by the following Column and remain interactive.
      MouseArea {
        anchors.fill: parent
      }

      Column {
        id: audioPanelContent
        anchors.fill: parent
        anchors.margins: 16
        spacing: 12

        Item {
          width: parent.width
          height: volumeLabel.implicitHeight

          Text {
            id: volumeLabel
            anchors.left: parent.left
            text: "Output volume"
            color: Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.heading * 0.68)
            font.weight: Font.DemiBold
          }

          Text {
            anchors.right: parent.right
            text: Math.round(root.outputVolume * 100) + "%"
            color: Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.heading * 0.68)
            font.weight: Font.DemiBold
          }
        }

        Item {
          width: parent.width
          height: 24

          Rectangle {
            id: volumeTrack
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 6
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.2)

            Rectangle {
              width: parent.width * root.outputVolume
              height: parent.height
              radius: parent.radius
              color: Color.lock.text
            }

            Rectangle {
              x: Math.max(0, Math.min(volumeTrack.width - width,
                volumeTrack.width * root.outputVolume - width / 2))
              anchors.verticalCenter: parent.verticalCenter
              width: 16
              height: 16
              radius: width / 2
              color: Color.lock.text
              border.width: sliderInput.activeFocus ? 2 : 0
              border.color: Color.lock.border
            }
          }

          MouseArea {
            id: sliderInput
            anchors.fill: parent
            hoverEnabled: true
            activeFocusOnTab: true
            Accessible.name: "Output volume"
            Accessible.description: Math.round(root.outputVolume * 100) + "%"

            function setVolume(mouseX) {
              root.wakeRequested()
              root.requestOutputVolume(mouseX / width)
            }

            onPressed: function(mouse) { setVolume(mouse.x) }
            onPositionChanged: function(mouse) { if (pressed) setVolume(mouse.x) }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
                root.requestOutputVolume(root.outputVolume - 0.05)
                event.accepted = true
              } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
                root.requestOutputVolume(root.outputVolume + 0.05)
                event.accepted = true
              } else if (event.key === Qt.Key_Home) {
                root.requestOutputVolume(0)
                event.accepted = true
              } else if (event.key === Qt.Key_End) {
                root.requestOutputVolume(1)
                event.accepted = true
              }
            }
          }
        }

        Rectangle {
          id: muteButton
          width: parent.width
          height: 40
          radius: Style.cornerRadius
          color: muteArea.containsMouse || muteArea.activeFocus
            ? Qt.rgba(Color.lock.text.r, Color.lock.text.g, Color.lock.text.b, 0.2)
            : Qt.rgba(Color.lock.text.r, Color.lock.text.g, Color.lock.text.b, 0.12)
          border.width: muteArea.activeFocus ? 1 : 0
          border.color: Color.lock.border

          Text {
            anchors.centerIn: parent
            text: (root.outputMuted ? "󰖁  Unmute output" : "󰕾  Mute output")
            color: Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.heading * 0.64)
            font.weight: Font.DemiBold
          }

          MouseArea {
            id: muteArea
            anchors.fill: parent
            hoverEnabled: true
            activeFocusOnTab: true
            Accessible.name: root.outputMuted ? "Unmute output" : "Mute output"
            onClicked: {
              root.wakeRequested()
              root.outputMuteToggled()
            }
            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                root.wakeRequested()
                root.outputMuteToggled()
                event.accepted = true
              }
            }
          }
        }
      }
    }

    // Stay above the audio dismissal catcher so Sound and power actions
    // receive the initial click while the panel is open.
    Row {
      id: powerActions
      z: 2
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: 36
      spacing: 12

      LockActionButton {
        id: audioButton
        actionLabel: "Sound"
        actionIcon: root.outputMuted ? "󰖁" : "󰕾"
        action: root.audioPanelToggled
      }

      LockActionButton {
        actionLabel: "Power off"
        actionIcon: "󰐥"
        action: function() { root.requestPowerAction("shutdown") }
      }

      LockActionButton {
        actionLabel: "Restart"
        actionIcon: "󰜉"
        action: function() { root.requestPowerAction("restart") }
      }
    }

    // Keep the destructive decision close to its originating controls while
    // the scrim prevents any interaction with the rest of the lock screen.
    FocusScope {
      id: powerConfirmation
      anchors.fill: parent
      z: 10
      visible: root.confirmationAction.length > 0
      focus: visible

      onVisibleChanged: {
        if (visible) Qt.callLater(cancelButton.forceActiveFocus)
      }

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          root.cancelPowerConfirmation()
          event.accepted = true
        } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
          if (confirmButton.activeFocus) cancelButton.forceActiveFocus()
          else confirmButton.forceActiveFocus()
          event.accepted = true
        }
      }

      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.7)

        MouseArea {
          anchors.fill: parent
          // Deliberately inert: only the explicit controls can dismiss or
          // confirm this blocking safety prompt.
        }
      }

      BorderSurface {
        id: confirmationPanel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        // Keep the panel 14px above the 40px power group, which sits 36px
        // above the screen edge. `powerActions` is a sibling of this
        // FocusScope, so it cannot be used as an anchor target here.
        anchors.bottomMargin: root.actionButtonHeight + 36 + 14
        width: Math.min(360, parent.width - root.outerMargin * 2)
        height: confirmationContent.implicitHeight + 32
        radius: Style.cornerRadius
        color: Qt.rgba(0, 0, 0, 0.9)
        // The foreground-derived lock border stays legible across themes
        // without turning the compact prompt into a bright alert surface.
        borderSpec: Border.flat(Color.lock.border, 1)

        Column {
          id: confirmationContent
          anchors.fill: parent
          anchors.margins: 16
          spacing: 8

          Text {
            width: parent.width
            text: root.confirmationAction === "restart" ? "Restart device?" : "Shut down device?"
            color: Color.lock.text
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.heading * 0.78)
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
          }

          Text {
            width: parent.width
            text: root.confirmationAction === "restart"
              ? "Your session will end, then the device will restart."
              : "Your session will end, then the device will turn off."
            color: Color.lock.placeholder
            font.family: Style.font.family
            font.pixelSize: Math.round(Style.font.heading * 0.58)
            wrapMode: Text.WordWrap
          }

          Item { width: 1; height: 2 }

          Row {
            width: parent.width
            spacing: 8

            component ConfirmationButton: Rectangle {
              id: button
              required property string label
              required property var action

              width: (parent.width - 8) / 2
              height: 38
              radius: Style.cornerRadius
              color: buttonMouse.containsMouse || button.activeFocus
                ? Qt.rgba(Color.lock.text.r, Color.lock.text.g, Color.lock.text.b, 0.16)
                : Qt.rgba(Color.lock.text.r, Color.lock.text.g, Color.lock.text.b, 0.09)
              border.width: button.activeFocus ? 1 : 0
              border.color: Color.lock.border
              activeFocusOnTab: true

              function trigger() { action() }

              Text {
                anchors.centerIn: parent
                width: parent.width - 12
                text: button.label
                color: Color.lock.text
                font.family: Style.font.family
                font.pixelSize: Math.round(Style.font.heading * 0.58)
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
              }

              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                  button.trigger()
                  event.accepted = true
                } else if (event.key === Qt.Key_Escape) {
                  root.cancelPowerConfirmation()
                  event.accepted = true
                } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                  if (button === cancelButton) confirmButton.forceActiveFocus()
                  else cancelButton.forceActiveFocus()
                  event.accepted = true
                }
              }

              MouseArea {
                id: buttonMouse
                anchors.fill: parent
                hoverEnabled: true
                Accessible.name: button.label
                onClicked: button.trigger()
              }
            }

            // The consequential action sits first; Cancel still receives the
            // initial focus so Enter remains the safe keyboard choice.
            ConfirmationButton {
              id: confirmButton
              label: root.confirmationAction === "restart" ? "Restart" : "Shut down"
              action: root.confirmPowerAction
            }

            ConfirmationButton {
              id: cancelButton
              label: "Cancel"
              action: root.cancelPowerConfirmation
            }
          }
        }
      }
    }

  }
}
