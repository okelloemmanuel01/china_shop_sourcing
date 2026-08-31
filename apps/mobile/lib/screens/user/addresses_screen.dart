import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';
import '../../providers/auth_provider.dart';
import '../../theme/pikup_colors.dart';
import '../../services/user_preferences_service.dart';
import 'location_picker_screen.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key});

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  List<SavedAddress> _addresses = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) return;
    await UserPreferencesService.instance.syncFromCloud(
      userId: userId,
      email: email,
      firebaseUid: auth.firebaseUid,
    );
    final list = await UserPreferencesService.instance.loadAddresses(userId);
    if (mounted) setState(() { _addresses = list; _loading = false; });
  }

  Future<void> _saveAddresses() async {
    final auth = context.read<AuthProvider>();
    final userId = auth.user?.id;
    final email = auth.user?.email;
    if (userId == null || email == null || email.isEmpty) return;
    await UserPreferencesService.instance.saveAddresses(
      userId,
      _addresses,
      email: email,
      firebaseUid: auth.firebaseUid,
    );
  }

  Future<void> _addAddress() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(builder: (_) => const LocationPickerScreen()),
    );
    if (result == null) return;

    final label = await _promptLabel();
    if (label == null || label.isEmpty) return;

    final userId = context.read<AuthProvider>().user?.id;
    if (userId == null) return;

    final location = result['location'] as LatLng?;
    final address = SavedAddress(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      label: label,
      address: result['address'] as String? ?? 'Selected location',
      latitude: location?.latitude,
      longitude: location?.longitude,
    );

    _addresses = [..._addresses, address];
    await _saveAddresses();
    if (mounted) setState(() {});
  }

  Future<String?> _promptLabel() async {
    final controller = TextEditingController(text: 'Home');
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Address Label'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'e.g. Home, Campus, Office',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAddress(SavedAddress address) async {
    _addresses = _addresses.where((a) => a.id != address.id).toList();
    await _saveAddresses();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.pikup;
    return Scaffold(
      appBar: AppBar(title: const Text('Delivery Addresses')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addAddress,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Add Address'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _addresses.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.location_on_outlined,
                            size: 64, color: c.iconMuted),
                        const SizedBox(height: 16),
                        Text('No saved addresses',
                            style: TextStyle(
                                fontSize: 18, color: c.textSecondary)),
                        const SizedBox(height: 8),
                        Text(
                          'Add a delivery address for faster checkout',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textSecondary),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                  itemCount: _addresses.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final address = _addresses[i];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: c.accent.withOpacity(0.12),
                          child: Icon(Icons.location_on, color: c.accent),
                        ),
                        title: Text(address.label,
                            style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text(address.address),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          onPressed: () => _deleteAddress(address),
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
