import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:scoutship/submit/data/submit_handler.dart';

class SubmitViewModel extends ChangeNotifier {
  final SubmitHandler _submit;
  String _text = '';
  String _note = '';
  File? _image;
  bool _loading = false;
  String? _error;
  int? _submissionId;

  SubmitViewModel(this._submit);

  String get text => _text;
  String get note => _note;
  File? get image => _image;
  bool get loading => _loading;
  String? get error => _error;
  int? get submissionId => _submissionId;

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
      _image = File(picked.path);
      _error = null;
      notifyListeners();
    }
  }

  Future<void> submit() async {
    if ((_text.isEmpty) && (_image == null)) {
      _error = 'Enter text or select an image';
      notifyListeners();
      return;
    }
    _loading = true;
    _error = null;
    notifyListeners();

    try {
      _submissionId = await _submit.submit(text: _text, image: _image, note: _note.isNotEmpty ? _note : null);
    } catch (e) {
      _error = e.toString();
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
