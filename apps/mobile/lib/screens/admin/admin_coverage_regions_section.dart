import 'dart:async';
import 'package:flutter/material.dart';
import '../../models/coverage_region.dart';
import '../../services/coverage_service.dart';
import '../seller/shop_location_picker_screen.dart';
import '../../theme/pikup_colors.dart';

class AdminCoverageRegionsSection extends StatefulWidget {
  const AdminCoverageRegionsSection({super.key});

  @override
  State<AdminCoverageRegionsSection> createState() => _AdminCoverageRegionsSectionState();
}

class _AdminCoverageRegionsSectionState extends State<AdminCoverageRegionsSection> {
  List<CoverageRegion> _regions = [];
  bool _loading = true;
  StreamSubscription? _sub;

  @override
  void initState() {
    super.initState();
    _load();
    _sub = CoverageService.instance.regionsStream().listen((regions) {
      if (mounted) setState(() => _regions = regions);
    });
  }

  Future<void> _load() async {
    final regions = await CoverageService.instance.getAllRegions();
    if (mounted) setState(() {
      _regions = regions;
      _loading = false;
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _openEditor([CoverageRegion? existing]) async {
    final result = await showModalBottomSheet<CoverageRegion>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _RegionEditorSheet(existing: existing),
    );

    if (result == null) return;
    final saved = await CoverageService.instance.saveRegion(result);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(saved ? 'Coverage region saved' : 'Failed to save region'),
      backgroundColor: saved ? Colors.green : Colors.red,
    ));
    if (saved) await _load();
  }

  Future<void> _deleteRegion(CoverageRegion region) async {
    if (region.id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete region?'),
        content: Text('Remove "${region.name}" from service coverage?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final deleted = await CoverageService.instance.deleteRegion(region.id!);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(deleted ? 'Region deleted' : 'Failed to delete region'),
      backgroundColor: deleted ? Colors.green : Colors.red,
    ));
    if (deleted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: context.pikup.accent)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Define areas where orders and rides are allowed. '
                'Customer and shop locations must fall inside an active region.',
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
              ),
            ),
            IconButton(
              onPressed: () => _openEditor(),
              icon: Icon(Icons.add_circle, color: context.pikup.accent),
              tooltip: 'Add region',
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_regions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade100),
            ),
            child: const Text(
              'No coverage regions yet. Add at least one region so customers can place orders and rides.',
              style: TextStyle(fontSize: 13),
            ),
          )
        else
          ..._regions.map((region) => _RegionCard(
                region: region,
                onEdit: () => _openEditor(region),
                onDelete: () => _deleteRegion(region),
                onToggle: (active) async {
                  final updated = CoverageRegion(
                    id: region.id,
                    name: region.name,
                    centerLatitude: region.centerLatitude,
                    centerLongitude: region.centerLongitude,
                    radiusKm: region.radiusKm,
                    isActive: active,
                    createdAt: region.createdAt,
                  );
                  await CoverageService.instance.saveRegion(updated);
                },
              )),
      ],
    );
  }
}

class _RegionCard extends StatelessWidget {
  final CoverageRegion region;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggle;

  const _RegionCard({
    required this.region,
    required this.onEdit,
    required this.onDelete,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(region.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
              ),
              Switch(
                value: region.isActive,
                activeColor: context.pikup.accent,
                onChanged: onToggle,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Radius: ${region.radiusKm.toStringAsFixed(1)} km',
            style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
          ),
          Text(
            'Center: ${region.centerLatitude.toStringAsFixed(5)}, ${region.centerLongitude.toStringAsFixed(5)}',
            style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              TextButton.icon(
                onPressed: onEdit,
                icon: const Icon(Icons.edit, size: 16),
                label: const Text('Edit'),
              ),
              TextButton.icon(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 16, color: Colors.red),
                label: const Text('Delete', style: TextStyle(color: Colors.red)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RegionEditorSheet extends StatefulWidget {
  final CoverageRegion? existing;
  const _RegionEditorSheet({this.existing});

  @override
  State<_RegionEditorSheet> createState() => _RegionEditorSheetState();
}

class _RegionEditorSheetState extends State<_RegionEditorSheet> {
  final _nameController = TextEditingController();
  double _radiusKm = 5;
  double? _latitude;
  double? _longitude;
  String? _address;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController.text = existing.name;
      _radiusKm = existing.radiusKm;
      _latitude = existing.centerLatitude;
      _longitude = existing.centerLongitude;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickCenter() async {
    final result = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => ShopLocationPickerScreen(
          initialLatitude: _latitude,
          initialLongitude: _longitude,
          initialAddress: _address,
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      _latitude = (result['latitude'] as num?)?.toDouble();
      _longitude = (result['longitude'] as num?)?.toDouble();
      _address = result['address'] as String?;
    });
  }

  void _save() {
    final name = _nameController.text.trim();
    if (name.isEmpty || _latitude == null || _longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a region name and set the center on the map'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    Navigator.pop(
      context,
      CoverageRegion(
        id: widget.existing?.id,
        name: name,
        centerLatitude: _latitude!,
        centerLongitude: _longitude!,
        radiusKm: _radiusKm,
        isActive: widget.existing?.isActive ?? true,
        createdAt: widget.existing?.createdAt ?? DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.existing == null ? 'Add Coverage Region' : 'Edit Coverage Region',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: InputDecoration(
              labelText: 'Region name',
              hintText: 'e.g. Nakasero, Makerere',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
          const SizedBox(height: 16),
          Text('Coverage radius: ${_radiusKm.toStringAsFixed(1)} km'),
          Slider(
            value: _radiusKm,
            min: 1,
            max: 25,
            divisions: 24,
            activeColor: context.pikup.accent,
            label: '${_radiusKm.toStringAsFixed(1)} km',
            onChanged: (v) => setState(() => _radiusKm = v),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickCenter,
            icon: const Icon(Icons.map_outlined),
            label: Text(_latitude == null ? 'Set region center on map' : 'Change region center'),
          ),
          if (_address != null) ...[
            const SizedBox(height: 8),
            Text(_address!, style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pikup.accent,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: const Text('Save Region'),
            ),
          ),
        ],
      ),
    );
  }
}
