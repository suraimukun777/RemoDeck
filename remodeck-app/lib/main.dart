import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:remodeck/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  runApp(RemoDeckApp(prefs: prefs));
}
