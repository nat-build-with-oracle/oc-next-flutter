/// The app speaks Thai or English. Each sentence stands where it is used, in both.
enum Lang { th, en }

Lang lang = Lang.en;

// ignore: non_constant_identifier_names
String L(String th, String en) => lang == Lang.th ? th : en;
