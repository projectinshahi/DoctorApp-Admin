/// "topic" -> "Topic", for labels built from a lower-case noun such as the
/// word a screen uses for a chapter ("topic", "subject", "syllabus").
String capitalizeFirst(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';
