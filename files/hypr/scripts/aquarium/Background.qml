import QtQuick 2.15

// Fond du bassin : lueur centrale très discrète (identique au thème SDDM).
Rectangle {
    anchors.fill: parent
    gradient: Gradient {
        GradientStop { position: 0.0; color: "#0a0a0b" }
        GradientStop { position: 0.5; color: "#0f1012" }
        GradientStop { position: 1.0; color: "#0a0a0b" }
    }
}
