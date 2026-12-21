import 'package:flutter/material.dart';

import '../store.dart';
import 'common.dart';

enum PinMode { set, enter, change }

/// Вход по PIN, первая установка и смена PIN.
class PinScreen extends StatefulWidget {
  final PinMode mode;
  final VoidCallback? onDone;
  const PinScreen({super.key, required this.mode, this.onDone});
  @override
  State<PinScreen> createState() => _PinScreenState();
}

class _PinScreenState extends State<PinScreen> {
  String pin = '';
  String? first;
  bool oldOk = false;
  String msg = '';

  String get title {
    switch (widget.mode) {
      case PinMode.enter:
        return 'Введите PIN';
      case PinMode.set:
        return first == null ? 'Придумайте PIN из 4 цифр' : 'Повторите PIN';
      case PinMode.change:
        if (!oldOk) return 'Введите текущий PIN';
        return first == null ? 'Новый PIN' : 'Повторите новый PIN';
    }
  }

  Future<void> _complete() async {
    final p = pin;
    await Future<void>.delayed(const Duration(milliseconds: 120));
    setState(() => pin = '');
    if (widget.mode == PinMode.enter) {
      if (store.checkPin(p)) {
        widget.onDone?.call();
      } else {
        setState(() => msg = 'Неверный PIN');
      }
      return;
    }
    if (widget.mode == PinMode.change && !oldOk) {
      if (store.checkPin(p)) {
        setState(() {
          oldOk = true;
          msg = '';
        });
      } else {
        setState(() => msg = 'Неверный PIN');
      }
      return;
    }
    if (first == null) {
      setState(() {
        first = p;
        msg = '';
      });
      return;
    }
    if (first != p) {
      setState(() {
        first = null;
        msg = 'PIN не совпал, попробуйте ещё раз';
      });
      return;
    }
    await store.setPin(p);
    if (!mounted) return;
    if (widget.mode == PinMode.change) {
      Navigator.pop(context);
      toast(context, 'PIN изменён');
    } else {
      widget.onDone?.call();
    }
  }

  void _key(String k) {
    if (k == 'del') {
      if (pin.isNotEmpty) setState(() => pin = pin.substring(0, pin.length - 1));
      return;
    }
    if (pin.length >= 4) return;
    setState(() {
      pin += k;
      msg = '';
    });
    if (pin.length == 4) _complete();
  }

  @override
  Widget build(BuildContext context) {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', 'del'];
    return Scaffold(
      appBar: widget.mode == PinMode.change ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text('Касса', style: TextStyle(fontSize: 34, fontWeight: FontWeight.w300)),
              const Muted('Мердан · казначей', size: 15),
              const SizedBox(height: 28),
              Text(title, style: const TextStyle(fontSize: 17)),
              const SizedBox(height: 16),
              Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < 4; i++)
                  Container(
                    width: 12,
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < pin.length ? accent(context) : null,
                      border: Border.all(color: i < pin.length ? accent(context) : muted(context)),
                    ),
                  ),
              ]),
              SizedBox(height: 28, child: Center(child: Text(msg, style: TextStyle(color: errC(context))))),
              SizedBox(
                width: 260,
                child: GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  childAspectRatio: 1.35,
                  children: [
                    for (final k in keys)
                      k.isEmpty
                          ? const SizedBox()
                          : TextButton(
                              onPressed: () => _key(k),
                              child: k == 'del'
                                  ? const Icon(Icons.backspace_outlined)
                                  : Text(k, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w300)),
                            ),
                  ],
                ),
              ),
              if (widget.mode == PinMode.set)
                const Padding(padding: EdgeInsets.only(top: 12), child: Muted('Вход по отпечатку пальца добавим в следующей сборке.', size: 13)),
            ]),
          ),
        ),
      ),
    );
  }
}
