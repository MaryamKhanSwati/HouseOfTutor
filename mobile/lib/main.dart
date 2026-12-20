import 'package:flutter/material.dart';
import 'package:house_of_tutor/LoginScreen.dart';
import 'package:house_of_tutor/ReminderWatcher.dart';
import 'package:house_of_tutor/NotificationWatcher.dart';
// rootNavigatorKey comes from ReminderWatcher.dart —
// the reminder popup is mounted above the Navigator
// (MaterialApp.builder), so it shows its full-screen
// dialog through this root navigator key.

void main() {
  runApp(const MyApp()); // 📍 ENTRY POINT
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {

    return MaterialApp(

      debugShowCheckedModeBanner: false,
      title: 'House of Tutor',

      // ➕ ADD — root navigator for the reminder popup
      navigatorKey: rootNavigatorKey,

      theme: ThemeData(
        primarySwatch: Colors.blue,
      ),

      // ➕ ADD THIS — hosts the class reminder popup
      builder: (context, child) {
        return Stack(
          children: [
            child ?? const SizedBox.shrink(),
            const ReminderWatcher(),
            const NotificationWatcher(),
          ],
        );
      },

      home: const LoginScreen(),

    );
  }
}
























// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/LoginScreen.dart';

// void main() {
//   runApp(const MyApp()); // 📍 ENTRY POINT
// }

// class MyApp extends StatelessWidget {
//   const MyApp({super.key});

//   @override
//   Widget build(BuildContext context) {

//     return MaterialApp(

//       // ================= APP SETTINGS =================
//       debugShowCheckedModeBanner: false,

//       title: 'House of Tutor',

//       theme: ThemeData(
//         primarySwatch: Colors.blue, // 🎨 Styling
//       ),

//       // ================= START SCREEN =================
//       home: const LoginScreen(), // 📍 FIRST SCREEN

//     );
//   }
// }


































// import 'package:flutter/material.dart';
// import 'package:house_of_tutor/LoginScreen.dart';
// import 'package:house_of_tutor/ReminderWatcher.dart';   // ➕ ADD
// // rootNavigatorKey comes from ReminderWatcher.dart —
// // the reminder popup is mounted above the Navigator
// // (MaterialApp.builder), so it shows its full-screen
// // dialog through this root navigator key.

// void main() {
//   runApp(const MyApp()); // 📍 ENTRY POINT
// }

// class MyApp extends StatelessWidget {
//   const MyApp({super.key});

//   @override
//   Widget build(BuildContext context) {

//     return MaterialApp(

//       debugShowCheckedModeBanner: false,
//       title: 'House of Tutor',

//       // ➕ ADD — root navigator for the reminder popup
//       navigatorKey: rootNavigatorKey,

//       theme: ThemeData(
//         primarySwatch: Colors.blue,
//       ),

//       // ➕ ADD THIS — hosts the class reminder popup
//       builder: (context, child) {
//         return Stack(
//           children: [
//             child ?? const SizedBox.shrink(),
//             const ReminderWatcher(),
//           ],
//         );
//       },

//       home: const LoginScreen(),

//     );
//   }
// }
























// // import 'package:flutter/material.dart';
// // import 'package:house_of_tutor/LoginScreen.dart';

// // void main() {
// //   runApp(const MyApp()); // 📍 ENTRY POINT
// // }

// // class MyApp extends StatelessWidget {
// //   const MyApp({super.key});

// //   @override
// //   Widget build(BuildContext context) {

// //     return MaterialApp(

// //       // ================= APP SETTINGS =================
// //       debugShowCheckedModeBanner: false,

// //       title: 'House of Tutor',

// //       theme: ThemeData(
// //         primarySwatch: Colors.blue, // 🎨 Styling
// //       ),

// //       // ================= START SCREEN =================
// //       home: const LoginScreen(), // 📍 FIRST SCREEN

// //     );
// //   }
// // }