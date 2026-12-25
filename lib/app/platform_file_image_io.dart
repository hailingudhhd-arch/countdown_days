import 'dart:io';

import 'package:flutter/painting.dart';

ImageProvider<Object> platformFileImage(String path) => FileImage(File(path));
