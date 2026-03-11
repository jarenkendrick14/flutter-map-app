import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';

import '../services/location_service.dart';
import '../widgets/bottom_info_card.dart';
import '../widgets/custom_top_bar.dart';

class GPSMapScreen extends StatefulWidget {
  const GPSMapScreen({super.key});

  @override
  State<GPSMapScreen> createState() => _GPSMapScreenState();
}

class _GPSMapScreenState extends State<GPSMapScreen> with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  final LocationService _locationService = LocationService();

  LatLng? _currentPosition;
  double _accuracy = 0.0;
  double _altitude = 0.0;
  double _speed = 0.0;
  
  bool _isLoading = true;
  bool _isMapReady = false;
  String _errorMessage = '';
  
  StreamSubscription<Position>? _positionStream;
  bool _followUser = true;

  @override
  void initState() {
    super.initState();
    _initializeLocation();
  }

  @override
  void dispose() {
    _positionStream?.cancel();
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initializeLocation() async {
    setState(() {
      _isLoading = true;
      _errorMessage = '';
    });

    bool hasPermission = await _locationService.checkPermissions();
    if (!hasPermission) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Location permissions denied or GPS disabled.\n'
            'Please enable GPS and grant location access to use this app.';
      });
      return;
    }

    try {
      Position position = await _locationService.getCurrentPosition();
      _updatePosition(position);
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to get current location: $e';
      });
      return;
    }

    _positionStream = _locationService.getPositionStream().listen(
      (Position position) {
        _updatePosition(position);
      },
      onError: (error) {
        setState(() {
          _errorMessage = 'Location stream error: $error';
        });
      },
    );
  }

  void _updatePosition(Position position) {
    if (!mounted) return;
    
    final newPos = LatLng(position.latitude, position.longitude);
    setState(() {
      _currentPosition = newPos;
      _accuracy = position.accuracy;
      _altitude = position.altitude;
      _speed = position.speed;
      _isLoading = false;
    });

    if (_followUser && _isMapReady) {
      _animatedMapMove(newPos, _mapController.camera.zoom);
    }
  }

  void _animatedMapMove(LatLng destLocation, double destZoom) {
    final latTween = Tween<double>(
      begin: _mapController.camera.center.latitude,
      end: destLocation.latitude,
    );
    final lngTween = Tween<double>(
      begin: _mapController.camera.center.longitude,
      end: destLocation.longitude,
    );
    final zoomTween = Tween<double>(
      begin: _mapController.camera.zoom,
      end: destZoom,
    );

    final controller = AnimationController(
      duration: const Duration(milliseconds: 500),
      vsync: this,
    );

    final Animation<double> animation = CurvedAnimation(
      parent: controller, 
      curve: Curves.easeInOut,
    );

    controller.addListener(() {
      _mapController.move(
        LatLng(latTween.evaluate(animation), lngTween.evaluate(animation)),
        zoomTween.evaluate(animation),
      );
    });

    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed) {
        controller.dispose();
      }
    });

    controller.forward();
  }

  void _centerOnUser() {
    if (_currentPosition != null && _isMapReady) {
      setState(() => _followUser = true);
      _animatedMapMove(_currentPosition!, 17.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: Stack(
        children: [
          if (_isLoading)
            _buildLoadingView(colorScheme)
          else if (_errorMessage.isNotEmpty)
            _buildErrorView(colorScheme)
          else
            _buildMapView(colorScheme),

          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: CustomTopBar(hasLocation: _currentPosition != null),
          ),

          if (_currentPosition != null && !_isLoading)
            Positioned(
              bottom: 24,
              left: 16,
              right: 16,
              child: BottomInfoCard(
                accuracy: _accuracy,
                latitude: _currentPosition!.latitude,
                longitude: _currentPosition!.longitude,
                altitude: _altitude,
                speed: _speed,
              ),
            ),
        ],
      ),
      floatingActionButton: (!_isLoading && _currentPosition != null)
          ? Padding(
              padding: const EdgeInsets.only(bottom: 140),
              child: FloatingActionButton(
                onPressed: _centerOnUser,
                backgroundColor: colorScheme.primaryContainer,
                foregroundColor: colorScheme.onPrimaryContainer,
                elevation: 4,
                child: Icon(
                  _followUser ? Icons.my_location : Icons.location_searching,
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildLoadingView(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colorScheme.primary, colorScheme.secondary],
        ),
      ),
      child: const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
            SizedBox(height: 24),
            Text(
              'Acquiring GPS Signal...',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Please wait while we find your location',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorView(ColorScheme colorScheme) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [colorScheme.errorContainer, colorScheme.surface],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.location_off_rounded,
                size: 80,
                color: colorScheme.error,
              ),
              const SizedBox(height: 24),
              Text(
                'Location Unavailable',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _errorMessage,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: colorScheme.onSurface.withValues(alpha: 0.7),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 32),
              FilledButton.icon(
                onPressed: _initializeLocation,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try Again'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _locationService.openSettings,
                icon: const Icon(Icons.settings_rounded),
                label: const Text('Open Settings'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMapView(ColorScheme colorScheme) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: _currentPosition ?? const LatLng(14.5995, 120.9842),
        initialZoom: 17.0,
        minZoom: 3.0,
        maxZoom: 19.0,
        onMapReady: () {
          if (mounted) {
            setState(() {
              _isMapReady = true;
            });
          }
        },
        onPositionChanged: (position, hasGesture) {
          if (hasGesture && mounted) {
            setState(() => _followUser = false);
          }
        },
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.yambao_punsalan_gpsmappingactivity',
          maxZoom: 19,
        ),
        if (_currentPosition != null)
          CircleLayer(
            circles: [
              CircleMarker(
                point: _currentPosition!,
                radius: _accuracy,
                useRadiusInMeter: true,
                color: colorScheme.primary.withValues(alpha: 0.1),
                borderColor: colorScheme.primary.withValues(alpha: 0.3),
                borderStrokeWidth: 1.5,
              ),
            ],
          ),
        if (_currentPosition != null)
          MarkerLayer(
            markers: [
              Marker(
                point: _currentPosition!,
                width: 40,
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colorScheme.primary.withValues(alpha: 0.2),
                      ),
                    ),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colorScheme.primary,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.4),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
