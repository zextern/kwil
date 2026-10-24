class OpenFile {
  String uri;
  String name;
  String text;
  String savedText;
  bool readOnly;

  OpenFile({
    required this.uri,
    required this.name,
    required this.text,
    String? savedText,
    this.readOnly = false,
  }) : savedText = savedText ?? text;

  bool get dirty => text != savedText;

  void markSaved(String value) {
    text = value;
    savedText = value;
  }
}

class FsEntry {
  final String path;
  final String name;
  final bool isDirectory;

  const FsEntry(
      {required this.path, required this.name, required this.isDirectory});
}
