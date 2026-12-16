import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutship/submit/data/submit_handler.dart';

class SubmitViewModel extends ChangeNotifier {
  final SubmitHandler _submit;
  String _text = '';
  String _note = '';
  XFile? _image;
  bool _loading = false;
  String? _error;
  int? _submissionId;
  bool _submitted = false;

  SubmitViewModel(this._submit);

  String get text => _text;
  String get note => _note;
  XFile? get image => _image;
  bool get loading => _loading;
  String? get error => _error;
  int? get submissionId => _submissionId;

  /// True once the current submission has been accepted by the API. The
  /// screen swaps to a success state so the user cannot accidentally
  /// re-submit (which would only come back as a duplicate).
  bool get submitted => _submitted;

  void setText(String value) {
    _text = value;
    _error = null;
    notifyListeners();
  }

  void setNote(String value) {
    _note = value;
    _error = null;
    notifyListeners();
  }

  Future<void> pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery);
    if (picked != null) {
      _image = picked;
      _error = null;
      notifyListeners();
    }
  }

  Future<void> submit() async {
    if (_text.isEmpty && _image == null) {
      _error = 'Enter text or select an image';
      notifyListeners();
      return;
    }
    _loading = true;
    _error = null;
    _submitted = false;
    _submissionId = null;
    notifyListeners();

    try {
      // Read raw bytes from the picked file — works on web (blob) and
      // native (file) alike, so the handler never needs dart:io.
      List<int>? imageBytes;
      String? imageFilename;
      if (_image != null) {
        imageBytes = await _image!.readAsBytes();
        imageFilename = _image!.name;
      }

      _submissionId = await _submit.submit(
        text: _text.isEmpty ? null : _text,
        imageBytes: imageBytes,
        imageFilename: imageFilename,
        note: _note.isNotEmpty ? _note : null,
      );
      _submitted = true;
    } on DuplicateSubmissionException catch (e) {
      _error = e.existingId == null
          ? 'This screenshot has already been submitted. Try a different one, '
              'or add the details as text instead.'
          : 'This screenshot was already submitted as reference #${e.existingId}. '
              'A reviewer is already looking at it.';
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Clears the form after a successful submission so the user can submit
  /// another opportunity.
  void startAnother() {
    _text = '';
    _note = '';
    _image = null;
    _error = null;
    _submissionId = null;
    _submitted = false;
    notifyListeners();
  }
}
