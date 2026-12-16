// SPDX-FileCopyrightText: 2013 - 2024 Jolla Ltd.
// SPDX-FileCopyrightText: 2019 Open Mobile Platform LLC.
// SPDX-FileCopyrightText: 2025 Jolla Mobile Ltd
//
// SPDX-License-Identifier: BSD-3-Clause

import QtQuick 2.0
import QtMultimedia 5.4
import Nemo.KeepAlive 1.2
import Sailfish.Silica 1.0
import Sailfish.Media 1.0
import Sailfish.Policy 1.0
import com.jolla.camera 1.0
import com.jolla.settings.system 1.0
import org.nemomobile.systemsettings 1.0
import "capture"
import "gallery"

Page {
    id: page

    property alias viewfinder: captureView.viewfinder
    readonly property DisplayStream previewDisplay: viewfinder ? viewfinder.displayStream : null

    property bool galleryActive
    property url galleryView
    readonly property bool captureModeActive: switcherView.currentIndex === 1
    readonly property bool galleryVisible: galleryLoader.visible
    readonly property int galleryIndex: galleryLoader.item ? galleryLoader.item.currentIndex : 0
    readonly property QtObject captureModel: galleryLoader.item ? galleryLoader.item.captureModel : null

    function togglePreviewDisplay() {
        if (!previewDisplay)
            return
        if (previewDisplay.requested)
            previewDisplay.requested = false
        else if (captureView.canStartPreviewDisplay)
            previewDisplay.requested = true
    }

    function resetZoom() {
        switcherView.resetZoom()
    }

    function returnToCaptureMode() {
        switcherView.returnToCaptureMode()
    }

    function showViewfinder(args) {
        if (captureView.idle && (args === "image" || args === "video")) {
            Settings.global.captureMode = args
        }
        returnToCaptureMode()
    }

    palette.colorScheme: Theme.LightOnDark

    _opaqueBackground: true

    allowedOrientations: captureView.inButtonLayout ? page.orientation : Orientation.All
    cutoutMode: CutoutMode.FullScreen

    // Back returns from the camera roll, ends the alternative preview or else leaves the
    // camera, though not in the middle of a capture.
    SoftKeys.left: page.galleryActive ? backToViewfinder
                   : page.previewDisplay && page.previewDisplay.requested
                     ? endPreviewDisplay
                     : captureView.idle ? null : backWhileCapturing
    SoftKeys.menu: page.galleryActive && galleryLoader.item ? galleryLoader.item.menu : cameraMenu

    SoftKeyAction {
        id: backToViewfinder

        actionType: SoftKeyAction.BackAction
        onTriggered: page.returnToCaptureMode()
    }

    SoftKeyAction {
        id: endPreviewDisplay

        actionType: SoftKeyAction.BackAction
        onTriggered: {
            if (page.previewDisplay)
                page.previewDisplay.requested = false
        }
    }

    DeviceInfo {
        id: deviceInfo
    }

    SoftKeyAction {
        id: backWhileCapturing

        actionType: SoftKeyAction.BackAction
        enabled: false
    }

    // Listed by visible when the menu opens; enabled is read live, so the items gray out
    // if a capture starts while the menu is up. A change the menu would show waits for
    // delayedClick.
    readonly property Item cameraMenu: ContextMenu {
        MenuItem {
            text: Settings.global.captureMode === "image"
                  ? //% "Video mode"
                    qsTrId("camera-me-video_mode")
                  : //% "Photo mode"
                    qsTrId("camera-me-photo_mode")
            enabled: captureView.idle
            onDelayedClick: Settings.global.captureMode = Settings.global.captureMode === "image" ? "video" : "image"
        }

        MenuItem {
            text: deviceInfo.hasFeature(DeviceInfo.FeatureKeypad)
                  ? //: Switches to the next camera; the left and right keys of the D-pad do the same
                    //% "Lens (D-pad L/R)"
                    qsTrId("camera-me-lens_dpad")
                  : //: Switches to the next camera
                    //% "Lens"
                    qsTrId("camera-me-lens")
            visible: captureView.camera.hasCameraOnBothSides
            enabled: captureView.idle && (!page.previewDisplay || !page.previewDisplay.requested)
            onDelayedClick: captureView.switchCamera(1)
        }

        MenuItem {
            text: page.previewDisplay && page.previewDisplay.requested
                  ? qsTrId(Settings.global.alternativeDisplayEndText)
                  : qsTrId(Settings.global.alternativeDisplayText)
            visible: page.previewDisplay && Settings.global.alternativeDisplayText
                     && Settings.global.alternativeDisplayEndText
                     && (page.previewDisplay.requested
                         || (page.previewDisplay.available && captureView.previewDisplayModeAllowed))
            enabled: page.previewDisplay && (page.previewDisplay.requested || captureView.canStartPreviewDisplay)
            onDelayedClick: page.togglePreviewDisplay()
        }

        MenuItem {
            //% "Camera roll"
            text: qsTrId("camera-me-camera_roll")
            enabled: captureView.idle
            onDelayedClick: switcherView.moveToGallery()
        }

        MenuItem {
            //% "Open QR code"
            text: qsTrId("camera-me-open_qr_code")
            visible: qrFilter.result.length !== 0
            enabled: captureView.idle
            onClicked: pageStack.animatorPush(Qt.resolvedUrl("settings/QrPage.qml"), { "text": qrFilter.result })
        }

        MenuItem {
            //% "Flash"
            text: qsTrId("camera-me-flash")
            visible: CameraConfigs.supportedFlashModes.length > 1
            enabled: captureView.idle
            onClicked: page._pickValue(text, CameraConfigs.supportedFlashModes, Settings.mode.flash,
                                       Settings.flashText, Settings.flashIcon,
                                       function (value) { Settings.mode.flash = value })
        }

        MenuItem {
            //% "Timer"
            text: qsTrId("camera-me-timer")
            enabled: captureView.idle
            onClicked: page._pickValue(text, [0, 3, 10, 15], Settings.mode.timer,
                                       Settings.timerText, Settings.timerIcon,
                                       function (value) { Settings.mode.timer = value })
        }

        MenuItem {
            text: Settings.global.viewfinderGrid === "none"
                  ? //% "Show grid"
                    qsTrId("camera-me-grid_show")
                  : //% "Hide grid"
                    qsTrId("camera-me-grid_hide")
            enabled: captureView.idle
            onDelayedClick: Settings.global.viewfinderGrid = Settings.global.viewfinderGrid === "none" ? "thirds" : "none"
        }

        MenuItem {
            // The modes the touch menu offers: it hides those without an icon.
            readonly property var modes: CameraConfigs.supportedWhiteBalanceModes.filter(function (mode) {
                return Settings.whiteBalanceIcon(mode) !== ""
            })

            //% "White balance"
            text: qsTrId("camera-me-white_balance")
            // With a color filter the camera forces automatic white balance, as the touch menu's disabling says.
            visible: modes.length > 1
                     && captureView.camera.imageProcessing.colorFilter === CameraImageProcessing.ColorFilterNone
            enabled: captureView.idle
            onClicked: page._pickValue(text, modes, Settings.global.whiteBalance,
                                       Settings.whiteBalanceText, Settings.whiteBalanceIcon,
                                       function (value) { Settings.global.whiteBalance = value })
        }

        MenuItem {
            //% "Light sensitivity"
            text: qsTrId("camera-me-light_sensitivity")
            visible: CameraConfigs.supportedIsoSensitivities.length > 1
            enabled: captureView.idle
            onClicked: page._pickValue(text, CameraConfigs.supportedIsoSensitivities, Settings.mode.iso,
                                       Settings.isoText, null,
                                       function (value) { Settings.mode.iso = value })
        }

        MenuItem {
            //% "Reset settings"
            text: qsTrId("camera-me-reset_settings")
            visible: !Settings.defaultSettings
            enabled: captureView.idle
            onDelayedClick: Settings.reset()
        }
    }

    function _pickValue(title, values, current, textFor, iconFor, onSelected) {
        pageStack.animatorPush(Qt.resolvedUrl("settings/ValuePickerPage.qml"), {
                                   "title": title, "values": values, "current": current,
                                   "textFor": textFor, "iconFor": iconFor
                               }).pageCompleted.connect(function (picker) {
            picker.selected.connect(onSelected)
        })
    }

    Item {
        parent: page.parent

        width: page.width
        height: page.height
        rotation: page.rotation

        anchors.centerIn: parent
        z: -1

        Rectangle {
            x: galleryItem.x
            y: galleryItem.y
            width: galleryItem.width
            height: galleryItem.height
            color: "black"
            visible: galleryItem.PagedView.exposed
        }
    }

    PagedView {
        id: switcherView

        readonly property bool transitioning: moving || returnToCaptureModeTimeout.running

        function resetZoom() {
            captureView.camera.digitalZoom = 1.0
        }

        function returnToCaptureMode() {
            if (Qt.application.active) {
                if (pageStack.currentPage === page) {
                    returnToCaptureModeTimeout.restart()
                    switcherView.currentIndex = 1
                }
            } else {
                pageStack.pop(page, PageStackAction.Immediate)
                moveTo(1, PagedView.Immediate)
            }
        }

        // What the touch swipe ends in. The loader is sourced as the transition handler
        // does it, and the timeout marks the move as a transition so galleryActive
        // updates when it settles.
        function moveToGallery() {
            if (galleryLoader.source == "") {
                galleryLoader.setSource(page.galleryView, { page: page })
            }
            returnToCaptureModeTimeout.restart()
            switcherView.currentIndex = 0
        }

        Timer {
            id: returnToCaptureModeTimeout

            interval: 300 //switcherView.highlightMoveDuration
        }

        width: page.width
        height: page.height
        wrapMode: PagedView.NoWrap

        interactive: (!galleryLoader.item || !galleryLoader.item.positionLocked)
                     && !captureView.recording
        currentIndex: 1
        focus: true

        Keys.onPressed: {
            if (!event.isAutoRepeat && event.key == Qt.Key_Camera) {
                switcherView.returnToCaptureMode()
            } else if (!event.isAutoRepeat && event.key === Qt.Key_F24
                       && page.previewDisplay
                       && (page.previewDisplay.requested
                           || (page.previewDisplay.available && captureView.previewDisplayModeAllowed))) {
                page.togglePreviewDisplay()
                event.accepted = true
            }
        }

        model: VisualItemModel {
            Item {
                id: galleryItem

                width: page.width
                height: page.height

                Loader {
                    id: galleryLoader

                    anchors.fill: parent
                    focus: true

                    asynchronous: true
                    visible: switcherView.moving || page.galleryActive || returnToCaptureModeTimeout.running
                }

                BusyIndicator {
                    anchors.centerIn: parent
                    size: BusyIndicatorSize.Large
                    running: galleryLoader.status == Loader.Loading
                }
            }

            CaptureView {
                id: captureView

                readonly property real _viewfinderPosition: orientation == Orientation.Portrait
                                                            || orientation == Orientation.Landscape
                                                            ? parent.x + x
                                                            : -parent.x - x
                width: page.width
                height: page.height

                active: true

                orientation: page.orientation
                pageRotation: page.rotation
                captureModel: page.captureModel
                orientationTransitionRunning: page.orientationTransitionRunning

                visible: switcherView.moving || captureView.active

                onLoaded: {
                    if (galleryLoader.source == "") {
                        galleryLoader.setSource(galleryView, { page: page })
                    }
                }

                CameraRollHint { z: 2 }
                CameraModeHint { z: 2 }

                Binding {
                    target: captureView.viewfinder
                    property: "x"
                    value: captureView.isPortrait
                           ? captureView._viewfinderPosition
                           : 0
                }

                Binding {
                    target: captureView.viewfinder
                    property: "y"
                    value: !captureView.isPortrait
                           ? captureView._viewfinderPosition
                             + (page.orientation == Orientation.Landscape
                                ? captureView.viewfinderOffset : -captureView.viewfinderOffset)
                           : (page.orientation == Orientation.Portrait ? captureView.viewfinderOffset
                                                                       : -captureView.viewfinderOffset)
                }
            }
        }

        onCurrentItemChanged: {
            if (!transitioning) {
                page.galleryActive = galleryItem.PagedView.isCurrentItem
                captureView.active = captureView.PagedView.isCurrentItem
            }
        }

        onTransitioningChanged: {
            if (!transitioning) {
                page.galleryActive = galleryItem.PagedView.isCurrentItem
                captureView.active = captureView.PagedView.isCurrentItem
            } else if (captureView.active) {
                if (galleryLoader.source == "") {
                    galleryLoader.setSource("gallery/GalleryView.qml", { page: page })
                } else if (galleryLoader.item) {
                    galleryLoader.item._positionViewAtBeginning()
                }
            }
        }
    }

    DisabledByMdmView {
        //% "Camera"
        activity: qsTrId("sailfish_browser-la-camera");
        enabled: !AccessPolicy.cameraEnabled
    }

    DisplayBlanking {
        preventBlanking: (galleryLoader.item && galleryLoader.item.playing)
                         || captureView.camera.videoRecorder.recorderState == CameraRecorder.RecordingState
    }
}
