import 'dart:async';
import 'dart:io';

import 'package:device_binding_kit/device_binding_kit.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:supabase/supabase.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Firebase when using FirestoreDeviceRepository
  await Firebase.initializeApp();

  runApp(const MyApp());
}

/// Example root widget demonstrating `device_binding_kit`.
class MyApp extends StatelessWidget {
  /// Creates [MyApp].
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Device Binding Kit Example',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
        useMaterial3: true,
      ),
      home: const AuthScreen(),
    );
  }
}

/// Interactive demo showcasing signup, login, backend toggle, and live eviction.
class AuthScreen extends StatefulWidget {
  /// Creates [AuthScreen].
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _useSupabase = false;
  String? _errorMessage;
  String? _successMessage;

  late DeviceRestrictionCoordinator _coordinator;
  StreamSubscription<DeviceEvictionEvent>? _evictionSub;

  @override
  void initState() {
    super.initState();
    _initCoordinator();
  }

  void _initCoordinator() {
    final deviceIdProvider = Platform.isAndroid
        ? AndroidDeviceIdProvider()
        : WindowsDeviceIdProvider();

    final DeviceRepository repository = _useSupabase
        ? SupabaseDeviceRepository(
            client: SupabaseClient(
              'https://your-project.supabase.co',
              'your-anon-key',
            ),
          )
        : FirestoreDeviceRepository();

    _coordinator = DeviceRestrictionCoordinator(
      deviceRepository: repository,
      deviceIdProvider: deviceIdProvider,
    );
  }

  void _startEvictionWatcher(String userId) {
    _evictionSub?.cancel();
    _evictionSub = _coordinator.watchDeviceEviction(userId).listen((
      event,
    ) async {
      await FirebaseAuth.instance.signOut();
      if (!mounted) return;
      setState(() {
        _successMessage = null;
        _errorMessage = 'Session ended: ${event.reason.name}';
      });
    });
  }

  @override
  void dispose() {
    _evictionSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignup() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await _coordinator.verifyDeviceForSignup();

      final credential = await FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          );

      final user = credential.user!;
      await _coordinator.initializeDeviceDocument(
        user.uid,
        userInfo: DeviceAuthUserInfo(email: user.email),
      );
      await _coordinator.verifyAndBindDevice(
        user.uid,
        userInfo: DeviceAuthUserInfo(email: user.email),
      );
      _startEvictionWatcher(user.uid);

      setState(() {
        _successMessage = 'Signup successful! Device bound permanently.';
      });
    } on DeviceAlreadyBoundException catch (e) {
      setState(() => _errorMessage = e.message);
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = 'Auth Error: ${e.message}');
    } catch (e) {
      setState(() => _errorMessage = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final credential = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );

      final user = credential.user!;
      await _coordinator.verifyAndBindDevice(
        user.uid,
        userInfo: DeviceAuthUserInfo(email: user.email),
      );
      _startEvictionWatcher(user.uid);

      setState(() {
        _successMessage = 'Login successful! Realtime watcher active.';
      });
    } on DeviceMismatchException catch (e) {
      await FirebaseAuth.instance.signOut();
      setState(() => _errorMessage = e.message);
    } on FirebaseAuthException catch (e) {
      setState(() => _errorMessage = 'Auth Error: ${e.message}');
    } catch (e) {
      setState(() => _errorMessage = 'Error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Binding Kit'),
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                title: const Text('Use Supabase Backend'),
                subtitle: Text(
                  _useSupabase
                      ? 'SupabaseDeviceRepository'
                      : 'FirestoreDeviceRepository',
                ),
                value: _useSupabase,
                onChanged: (val) {
                  setState(() {
                    _useSupabase = val;
                    _initCoordinator();
                  });
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _emailController,
                decoration: const InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.email),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (value) {
                  if (value == null || !value.contains('@')) {
                    return 'Please enter a valid email';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _passwordController,
                decoration: const InputDecoration(
                  labelText: 'Password',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.lock),
                ),
                obscureText: true,
                validator: (value) {
                  if (value == null || value.length < 6) {
                    return 'Password must be at least 6 characters';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isLoading ? null : _handleSignup,
                child: const Text('Sign Up (Bind Device)'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _isLoading ? null : _handleLogin,
                child: const Text('Login (Verify Device)'),
              ),
              const SizedBox(height: 24),
              if (_errorMessage != null)
                Text(_errorMessage!, style: const TextStyle(color: Colors.red)),
              if (_successMessage != null)
                Text(
                  _successMessage!,
                  style: const TextStyle(color: Colors.green),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
