// ignore: deprecated_member_use
import 'package:flutter/material.dart';

class ListerAccount {
  const ListerAccount(this.id, this.name, this.pin);
  final String id;
  final String name;
  final String pin;
}

// Classroom accounts for the local app only.
const _accounts = [
  ListerAccount('STAFF-L01', 'Demo Lister 01', '1001'),
  ListerAccount('STAFF-L02', 'Demo Lister 02', '1002'),
  ListerAccount('STAFF-L03', 'Demo Lister 03', '1003'),
];

class ListerSignInGate extends StatefulWidget {
  const ListerSignInGate({super.key, required this.buildSession});

  final Widget Function(ListerAccount account, VoidCallback signOut)
      buildSession;

  @override
  State<ListerSignInGate> createState() => _ListerSignInGateState();
}

class _ListerSignInGateState extends State<ListerSignInGate> {
  ListerAccount? _signedIn;
  ListerAccount _chosen = _accounts.first;
  final _pin = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _signIn() {
    setState(() {
      if (_pin.text.trim() == _chosen.pin) {
        _signedIn = _chosen;
        _error = null;
        _pin.clear();
      } else {
        _error = 'Incorrect PIN for this lister.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_signedIn case final account?) {
      return widget.buildSession(
          account, () => setState(() => _signedIn = null));
    }

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(24),
              children: [
                Text('Landing Ledger',
                    style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                const Text('Sign in to your demo lister account.'),
                const SizedBox(height: 24),
                DropdownButtonFormField<ListerAccount>(
                  initialValue: _chosen,
                  decoration: const InputDecoration(labelText: 'Lister'),
                  items: _accounts
                      .map((account) => DropdownMenuItem(
                            value: account,
                            child: Text(account.name),
                          ))
                      .toList(),
                  onChanged: (account) => setState(() {
                    _chosen = account!;
                    _pin.clear();
                    _error = null;
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pin,
                  decoration:
                      InputDecoration(labelText: 'PIN', errorText: _error),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _signIn(),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: _signIn, child: const Text('Sign in')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
