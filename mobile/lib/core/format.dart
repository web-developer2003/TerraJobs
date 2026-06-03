import 'package:intl/intl.dart';

final _som = NumberFormat.decimalPattern('en');

/// Format an amount as "150 000 so'm".
String formatSom(num amount) => "${_som.format(amount)} so'm";
