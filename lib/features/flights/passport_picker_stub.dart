/// Non-web stub for the passport picker.
///
/// The app ships as Flutter web only; this stub exists so the widget
/// test VM can compile the form without dart:js_interop. It never picks
/// anything — on this platform there is no file input to open.
library;

class PickedPassport {
  const PickedPassport(
      {required this.name, required this.dataUri, required this.bytes});

  final String name;

  /// data:image/jpeg;base64,… — already downscaled on the web side.
  final String dataUri;
  final int bytes;
}

Future<PickedPassport?> pickPassportImage() async => null;
