import 'package:flutter/material.dart';

class FarmAppMark extends StatelessWidget {
  const FarmAppMark({super.key, this.size = 112});

  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Agricore',
      image: true,
      child: SizedBox.square(
        dimension: size,
        child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
      ),
    );
  }
}
