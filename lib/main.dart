import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:ui'; // For ImageFilter
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:geocoding/geocoding.dart'; // For converting city name to coordinates
import 'package:geolocator/geolocator.dart'; // For getting GPS location
import 'dart:async'; // For Timer for debouncing

void main() {
  runApp(const WeatherApp());
}

class WeatherApp extends StatelessWidget {
  const WeatherApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Classy Weather App',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        textTheme: GoogleFonts.robotoTextTheme( // Using Roboto for materialistic feel
          Theme.of(context).textTheme,
        ),
      ),
      home: const WeatherHomeScreen(),
    );
  }
}

// --- Weather Data Model ---
class WeatherData {
  final String cityName;
  final double temperature;
  final String weatherDescription;
  final String weatherIconCode;
  final int humidity;
  final double windSpeed;
  final int aqi; // Mocked for now, as OpenWeatherMap current API doesn't directly provide AQI
  final double visibility;
  final int uvIndex; // Mocked for now
  final DateTime sunrise;
  final DateTime sunset;
  final DateTime currentTime; // Added to display current time based on fetched data

  WeatherData({
    required this.cityName,
    required this.temperature,
    required this.weatherDescription,
    required this.weatherIconCode,
    required this.humidity,
    required this.windSpeed,
    this.aqi = 50, // Default mock value
    this.visibility = 10.0, // Default mock value
    this.uvIndex = 5, // Default mock value
    required this.sunrise,
    required this.sunset,
    required this.currentTime,
  });

  factory WeatherData.fromJson(Map<String, dynamic> json, String cityName) {
    // Convert Kelvin to Celsius
    final double tempCelsius = json['main']['temp'] - 273.15;

    // Convert Unix timestamp to DateTime
    final sunriseTime = DateTime.fromMillisecondsSinceEpoch(json['sys']['sunrise'] * 1000, isUtc: true).toLocal();
    final sunsetTime = DateTime.fromMillisecondsSinceEpoch(json['sys']['sunset'] * 1000, isUtc: true).toLocal();
    final currentTime = DateTime.fromMillisecondsSinceEpoch(json['dt'] * 1000, isUtc: true).toLocal();


    return WeatherData(
      cityName: cityName,
      temperature: tempCelsius,
      weatherDescription: json['weather'][0]['description'],
      weatherIconCode: json['weather'][0]['icon'],
      humidity: json['main']['humidity'],
      windSpeed: json['wind']['speed'].toDouble(),
      sunrise: sunriseTime,
      sunset: sunsetTime,
      currentTime: currentTime,
      // AQI, Visibility, UV Index are mocked as they are not directly in the current weather API
      aqi: 50 + (tempCelsius.toInt() % 10), // Simple dynamic mock
      visibility: json['visibility'] / 1000.0, // Convert meters to kilometers
      uvIndex: (tempCelsius.toInt() % 10) + 2, // Simple dynamic mock
    );
  }
}

// --- Weather Service ---
class WeatherService {
  static const String _apiKey = 'd3b3c4d539d9864ef7631d2df7afce96'; // REPLACE WITH YOUR ACTUAL API KEY
  static const String _baseUrl = 'https://api.openweathermap.org/data/2.5/weather';
  static const String _geoApiBaseUrl = 'http://api.openweathermap.org/geo/1.0/direct';

  Future<WeatherData> fetchWeatherByCity(String city) async {
    try {
      List<Location> locations = await locationFromAddress(city);
      if (locations.isEmpty) {
        throw Exception('Location not found for "$city"');
      }
      final lat = locations.first.latitude;
      final lon = locations.first.longitude;
      return await _fetchWeatherByCoordinates(lat, lon, city);
    } catch (e) {
      throw Exception('Error fetching weather for "$city": $e');
    }
  }

  Future<WeatherData> _fetchWeatherByCoordinates(double lat, double lon, String cityName) async {
    final url = Uri.parse('$_baseUrl?lat=$lat&lon=$lon&appid=$_apiKey');
    final response = await http.get(url);

    if (response.statusCode == 200) {
      final Map<String, dynamic> data = json.decode(response.body);
      return WeatherData.fromJson(data, cityName);
    } else {
      throw Exception('Failed to load weather data: ${response.statusCode} ${response.body}');
    }
  }

  Future<String?> getCurrentCityFromCoordinates(double lat, double lon) async {
    try {
      List<Placemark> placemarks = await placemarkFromCoordinates(lat, lon);
      if (placemarks.isNotEmpty) {
        return placemarks.first.locality ?? placemarks.first.subAdministrativeArea ?? placemarks.first.administrativeArea;
      }
    } catch (e) {
      print('Error getting city name from coordinates: $e');
    }
    return null;
  }

  Future<List<String>> searchCities(String query) async {
    if (query.isEmpty) return [];
    try {
      final url = Uri.parse('$_geoApiBaseUrl?q=$query&limit=5&appid=$_apiKey'); // Limit to 5 results
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((item) {
          String city = item['name'];
          if (item['state'] != null && item['state'].isNotEmpty) {
            city += ', ${item['state']}';
          }
          if (item['country'] != null && item['country'].isNotEmpty) {
            city += ', ${item['country']}';
          }
          return city;
        }).toList();
      } else {
        print('Failed to search cities: ${response.statusCode} ${response.body}');
        return [];
      }
    } catch (e) {
      print('Error searching cities: $e');
      return [];
    }
  }
}

class WeatherHomeScreen extends StatefulWidget {
  const WeatherHomeScreen({super.key});

  @override
  State<WeatherHomeScreen> createState() => _WeatherHomeScreenState();
}

class _WeatherHomeScreenState extends State<WeatherHomeScreen> {
  bool _showFullWeeklyForecast = false;
  WeatherData? _weatherData;
  bool _isLoading = true;
  String? _errorMessage;
  final WeatherService _weatherService = WeatherService();
  String _currentDisplayedCity = 'New York'; // City currently displayed
  String? _currentGpsCity; // City detected by GPS

  final List<String> _predefinedCities = [
    'London',
    'Paris',
    'Tokyo',
    'Sydney',
    'Dubai',
    'Berlin',
    'Rome',
    'Cairo',
    'Rio de Janeiro',
    'Mumbai',
    'Shanghai',
    'Mexico City',
    'Istanbul',
    'Buenos Aires',
    'Lagos',
    'Karachi',
    'Dhaka',
    'Chongqing',
    'Osaka',
    'Manila',
    'Los Angeles',
    'Chicago',
    'Toronto',
    'Vancouver',
    'Madrid',
    'Barcelona',
    'Amsterdam',
    'Stockholm',
    'Oslo',
    'Copenhagen',
    'Helsinki',
    'Warsaw',
    'Prague',
    'Budapest',
    'Vienna',
    'Zurich',
    'Geneva',
    'Brussels',
    'Dublin',
    'Lisbon',
    'Athens',
    'Seoul',
    'Bangkok',
    'Ho Chi Minh City',
    'Jakarta',
    'Kuala Lumpur',
    'Singapore',
    'New Delhi',
    'Bangalore',
    'Chennai',
    'Hyderabad',
    'Kolkata',
    'Lahore',
    'Santiago',
    'Lima',
    'Bogota',
    'Caracas',
    'Santiago',
    'Lima',
    'Bogota',
    'Caracas',
    'Addis Ababa',
    'Nairobi',
    'Cape Town',
    'Johannesburg',
    'Alexandria',
    'Casablanca',
    'Algiers',
    'Tunis',
    'Accra',
    'Kinshasa',
    'Khartoum',
    'Luanda',
    'Dar es Salaam',
    'Abidjan',
    'Durban',
    'Pretoria',
    'Giza',
    'Faisalabad',
    'Ankara',
    'Baghdad',
    'Riyadh',
    'Jeddah',
    'Tehran',
    'Mashhad',
    'Isfahan',
    'Shiraz',
    'Damascus',
    'Amman',
    'Beirut',
    'Jerusalem',
    'Kuwait City',
    'Doha',
    'Abu Dhabi',
    'Sharjah',
    'Muscat',
    'Baku',
    'Tbilisi',
    'Yerevan',
    'Kyiv',
    'Saint Petersburg',
    'Novosibirsk',
    'Yekaterinburg',
    'Nizhny Novgorod',
    'Kazan',
    'Samara',
    'Omsk',
    'Chelyabinsk',
    'Rostov-on-Don',
    'Ufa',
    'Perm',
    'Volgograd',
    'Krasnoyarsk',
    'Voronezh',
    'Saratov',
    'Tolyatti',
    'Izhevsk',
    'Khabarovsk',
    'Ulyanovsk',
    'Vladivostok',
    'Irkutsk',
    'Barnaul',
    'Tomsk',
    'Kemerovo',
    'Ryazan',
    'Astrakhan',
    'Penza',
    'Lipetsk',
    'Tula',
    'Kirov',
    'Cheboksary',
    'Kaliningrad',
    'Kursk',
    'Stavropol',
    'Ulan-Ude',
    'Magnitogorsk',
    'Sochi',
    'Arkhangelsk',
    'Murmansk',
    'Vladikavkaz',
    'Grozny',
    'Makhachkala',
    'Nazran',
    'Elista',
    'Cherkessk',
    'Maykop',
    'Nalchik',
    'Gorno-Altaysk',
    'Kyzyl',
    'Abakan',
    'Norilsk',
    'Yakutsk',
    'Magadan',
    'Petropavlovsk-Kamchatsky',
    'Yuzhno-Sakhalinsk',
    'Anadyr',
    'Birobidzhan',
    'Blagoveshchensk',
    'Chita',
    'Komsomolsk-on-Amur',
    'Nakhodka',
    'Ussuriysk',
    'Artem',
    'Lesozavodsk',
    'Spassk-Dalny',
    'Bolshoy Kamen',
    'Dalnegorsk',
    'Partizansk',
    'Fokino',
    'Slavyanka',
    'Zarubino',
    'Vladivostok',
    'Nakhodka',
    'Ussuriysk',
    'Artem',
    'Lesozavodsk',
    'Spassk-Dalny',
    'Bolshoy Kamen',
    'Dalnegorsk',
    'Partizansk',
    'Fokino',
    'Slavyanka',
    'Zarubino',
    'Khabarovsk',
    'Komsomolsk-on-Amur',
    'Blagoveshchensk',
    'Birobidzhan',
    'Anadyr',
    'Yuzhno-Sakhalinsk',
    'Petropavlovsk-Kamchatsky',
    'Magadan',
    'Yakutsk',
    'Norilsk',
    'Abakan',
    'Kyzyl',
    'Gorno-Altaysk',
    'Nalchik',
    'Maykop',
    'Cherkessk',
    'Elista',
    'Nazran',
    'Makhachkala',
    'Grozny',
    'Vladikavkaz',
    'Murmansk',
    'Arkhangelsk',
    'Sochi',
    'Magnitogorsk',
    'Ulan-Ude',
    'Stavropol',
    'Kursk',
    'Kaliningrad',
    'Cheboksary',
    'Kirov',
    'Tula',
    'Lipetsk',
    'Penza',
    'Astrakhan',
    'Ryazan',
    'Kemerovo',
    'Tomsk',
    'Barnaul',
    'Irkutsk',
    'Vladivostok',
    'Ulyanovsk',
    'Khabarovsk',
    'Izhevsk',
    'Tolyatti',
    'Saratov',
    'Voronezh',
    'Krasnoyarsk',
    'Volgograd',
    'Perm',
    'Ufa',
    'Rostov-on-Don',
    'Chelyabinsk',
    'Omsk',
    'Samara',
    'Kazan',
    'Nizhny Novgorod',
    'Yekaterinburg',
    'Novosibirsk',
    'Saint Petersburg',
    'Kyiv',
    'Yerevan',
    'Tbilisi',
    'Baku',
    'Muscat',
    'Sharjah',
    'Abu Dhabi',
    'Doha',
    'Kuwait City',
    'Jerusalem',
    'Beirut',
    'Amman',
    'Damascus',
    'Shiraz',
    'Isfahan',
    'Mashhad',
    'Tehran',
    'Jeddah',
    'Riyadh',
    'Baghdad',
    'Ankara',
    'Faisalabad',
    'Giza',
    'Pretoria',
    'Durban',
    'Abidjan',
    'Dar es Salaam',
    'Luanda',
    'Khartoum',
    'Kinshasa',
    'Accra',
    'Tunis',
    'Algiers',
    'Casablanca',
    'Alexandria',
    'Johannesburg',
    'Cape Town',
    'Nairobi',
    'Addis Ababa',
    'Caracas',
    'Bogota',
    'Lima',
    'Santiago',
    'Lahore',
    'Kolkata',
    'Hyderabad',
    'Chennai',
    'Bangalore',
    'New Delhi',
    'Singapore',
    'Kuala Lumpur',
    'Jakarta',
    'Ho Chi Minh City',
    'Bangkok',
    'Seoul',
    'Athens',
    'Lisbon',
    'Dublin',
    'Brussels',
    'Geneva',
    'Zurich',
    'Vienna',
    'Budapest',
    'Prague',
    'Warsaw',
    'Helsinki',
    'Copenhagen',
    'Oslo',
    'Stockholm',
    'Amsterdam',
    'Barcelona',
    'Madrid',
    'Vancouver',
    'Toronto',
    'Chicago',
    'Los Angeles',
    'Manila',
    'Osaka',
    'Chongqing',
    'Dhaka',
    'Karachi',
    'Lagos',
    'Buenos Aires',
    'Istanbul',
    'Mexico City',
    'Shanghai',
  ]..sort(); // Sort alphabetically

  @override
  void initState() {
    super.initState();
    _fetchInitialWeatherData();
  }

  Future<void> _fetchInitialWeatherData() async {
    await _determinePositionAndFetchWeather();
  }

  Future<void> _fetchWeatherData([String? city]) async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final targetCity = city ?? _currentDisplayedCity;
      final data = await _weatherService.fetchWeatherByCity(targetCity);
      setState(() {
        _weatherData = data;
        _currentDisplayedCity = targetCity;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _isLoading = false;
      });
    }
  }

  Future<void> _determinePositionAndFetchWeather() async {
    bool serviceEnabled;
    LocationPermission permission;

    // Test if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _errorMessage = 'Location services are disabled. Please enable them.';
      _isLoading = false;
      setState(() {});
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        _errorMessage = 'Location permissions are denied.';
        _isLoading = false;
        setState(() {});
        await _fetchWeatherData('New York'); // Fallback to default city
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      _errorMessage = 'Location permissions are permanently denied, we cannot request permissions.';
      _isLoading = false;
      setState(() {});
      await _fetchWeatherData('New York'); // Fallback to default city
      return;
    }

    // When we reach here, permissions are granted and we can continue accessing the position of the device.
    try {
      Position position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.low);
      String? gpsCity = await _weatherService.getCurrentCityFromCoordinates(position.latitude, position.longitude);
      setState(() {
        _currentGpsCity = gpsCity;
        if (gpsCity != null) {
          _currentDisplayedCity = gpsCity;
        }
      });
      await _fetchWeatherData(_currentDisplayedCity);
    } catch (e) {
      _errorMessage = 'Could not get GPS location: $e';
      _isLoading = false;
      setState(() {});
      await _fetchWeatherData('New York'); // Fallback to default city
    }
  }

  // Helper to get weather vibe color for the central circle
  Color _getWeatherVibeColor(String description) {
    if (description.contains('clear')) {
      return Colors.amber.shade300.withOpacity(0.4);
    } else if (description.contains('cloud')) {
      return Colors.blueGrey.shade300.withOpacity(0.4);
    } else if (description.contains('rain') || description.contains('drizzle')) {
      return Colors.indigo.shade300.withOpacity(0.4);
    } else if (description.contains('snow')) {
      return Colors.lightBlue.shade100.withOpacity(0.4);
    } else {
      return Colors.blue.shade300.withOpacity(0.4);
    }
  }

  // Helper to get background gradient based on weather (Enhanced for Liquid Glass)
  LinearGradient _getBackgroundGradient(String description) {
    List<Color> colors;
    if (description.contains('clear')) {
      colors = [
        const Color(0xFF8E24AA), // Deep Purple
        const Color(0xFFD81B60), // Reddish Pink
        const Color(0xFF2196F3), // Bright Blue
      ];
    } else if (description.contains('cloud')) {
      colors = [
        const Color(0xFF263238), // Dark Blue Grey
        const Color(0xFF455A64), // Medium Blue Grey
        const Color(0xFF78909C), // Light Blue Grey
      ];
    } else if (description.contains('rain') || description.contains('drizzle')) {
      colors = [
        const Color(0xFF0D47A1), // Dark Blue
        const Color(0xFF1976D2), // Medium Blue
        const Color(0xFF42A5F5), // Light Blue
      ];
    } else if (description.contains('snow')) {
      colors = [
        const Color(0xFF1A237E), // Deep Indigo
        const Color(0xFF3F51B5), // Medium Indigo
        const Color(0xFF9FA8DA), // Light Indigo
      ];
    } else {
      colors = [
        const Color(0xFF0D47A1), // Default Dark Blue
        const Color(0xFF1976D2), // Default Medium Blue
        const Color(0xFF42A5F5), // Default Light Blue
      ];
    }
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: colors,
    );
  }

  // Helper to get AQI panel color
  Color _getAqiPanelColor(int aqi) {
    if (aqi <= 50) return Colors.green.shade300.withOpacity(0.4);
    if (aqi <= 100) return Colors.yellow.shade300.withOpacity(0.4);
    if (aqi <= 150) return Colors.orange.shade300.withOpacity(0.4);
    return Colors.red.shade300.withOpacity(0.4);
  }

  // Helper to get Visibility panel color
  Color _getVisibilityPanelColor(double visibility) {
    if (visibility >= 10.0) return Colors.lightBlue.shade300.withOpacity(0.4);
    if (visibility >= 5.0) return Colors.blueGrey.shade300.withOpacity(0.4);
    return Colors.grey.shade300.withOpacity(0.4);
  }

  // Helper to get UV Index glow color
  Color _getUvIndexGlowColor(int uvIndex) {
    if (uvIndex <= 2) return Colors.orange.shade100.withOpacity(0.2);
    if (uvIndex <= 5) return Colors.orange.shade300.withOpacity(0.4);
    if (uvIndex <= 7) return Colors.deepOrange.shade400.withOpacity(0.6);
    if (uvIndex <= 10) return Colors.red.shade400.withOpacity(0.7);
    return Colors.red.shade700.withOpacity(0.8);
  }

  // Reusable Glassy Panel Widget (for rectangular panels)
  Widget _buildGlassPanel({
    required Widget child,
    double borderRadius = 20.0,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16.0),
    Color? backgroundColor,
    List<BoxShadow>? boxShadow,
    DecorationImage? backgroundImage,
    GestureTapCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0), // Increased blur for liquid glass
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            padding: padding,
            decoration: BoxDecoration(
              color: backgroundColor ?? Colors.white.withOpacity(0.08), // More transparent
              borderRadius: BorderRadius.circular(borderRadius),
              border: Border.all(color: Colors.white.withOpacity(0.1), width: 0.5), // Fainter border
              boxShadow: boxShadow ?? [ // Subtle shadow for depth
                BoxShadow(
                  color: Colors.black.withOpacity(0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 5),
                ),
              ],
              image: backgroundImage,
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  // New Reusable Circular Glassy Panel Widget
  Widget _buildCircularGlassPanel({
    required Widget child,
    double size = 150.0, // Fixed size for circular panels
    EdgeInsetsGeometry padding = const EdgeInsets.all(16.0),
    Color? backgroundColor,
    List<BoxShadow>? boxShadow,
    DecorationImage? backgroundImage,
    GestureTapCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: size,
        height: size,
        child: ClipOval( // Clip to oval for perfect circle
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18.0, sigmaY: 18.0), // Increased blur for liquid glass
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeInOut,
              padding: padding,
              decoration: BoxDecoration(
                color: backgroundColor ?? Colors.white.withOpacity(0.08), // More transparent
                shape: BoxShape.circle, // Ensure circular shape
                border: Border.all(color: Colors.white.withOpacity(0.1), width: 0.5), // Fainter border
                boxShadow: boxShadow ?? [ // Subtle shadow for depth
                  BoxShadow(
                    color: Colors.black.withOpacity(0.1),
                    blurRadius: 10,
                    offset: const Offset(0, 5),
                  ),
                ],
                image: backgroundImage,
              ),
              child: Center(child: child), // Center content in circle
            ),
          ),
        ),
      ),
    );
  }


  // --- Location Selection Modal ---
  void _showLocationSelectionModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent, // Make background transparent to show blur
      isScrollControlled: true, // Allow modal to take full height if needed
      builder: (BuildContext context) {
        return StatefulBuilder( // Use StatefulBuilder to manage state within the modal
          builder: (BuildContext context, StateSetter modalSetState) {
            TextEditingController searchController = TextEditingController();
            List<String> searchResults = [];
            bool isSearching = false;
            Timer? _debounce;

            void _onSearchChanged(String query) {
              if (_debounce?.isActive ?? false) _debounce!.cancel();
              _debounce = Timer(const Duration(milliseconds: 500), () async {
                if (query.isEmpty) {
                  modalSetState(() {
                    searchResults = [];
                    isSearching = false;
                  });
                  return;
                }
                modalSetState(() {
                  isSearching = true;
                });
                List<String> results = await _weatherService.searchCities(query);
                modalSetState(() {
                  searchResults = results;
                  isSearching = false;
                });
              });
            }

            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom), // Adjust for keyboard
              child: _buildGlassPanel(
                borderRadius: 25.0,
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Select City',
                      style: GoogleFonts.roboto(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Search Bar
                    TextField(
                      controller: searchController,
                      onChanged: _onSearchChanged,
                      style: GoogleFonts.roboto(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'Search for a city...',
                        hintStyle: GoogleFonts.roboto(color: Colors.white54),
                        prefixIcon: const FaIcon(FontAwesomeIcons.magnifyingGlass, color: Colors.white70),
                        filled: true,
                        fillColor: Colors.white.withOpacity(0.1),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(15.0),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    // Current GPS Location
                    if (_currentGpsCity != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Your Current Location:',
                            style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                          ),
                          const SizedBox(height: 8),
                          _buildGlassPanel(
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                            backgroundColor: _currentDisplayedCity == _currentGpsCity ? Colors.blue.withOpacity(0.3) : Colors.white.withOpacity(0.1),
                            onTap: () {
                              Navigator.pop(context);
                              _fetchWeatherData(_currentGpsCity!);
                            },
                            child: Row(
                              children: [
                                FaIcon(FontAwesomeIcons.locationDot, color: Colors.white, size: 20),
                                const SizedBox(width: 10),
                                Text(
                                  _currentGpsCity!,
                                  style: GoogleFonts.roboto(fontSize: 18, color: Colors.white),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ],
                      ),
                    // Display search results or predefined cities
                    isSearching
                        ? const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(Colors.white)),
                    )
                        : (searchResults.isNotEmpty) // Only show search results if not empty
                        ? Expanded(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: searchResults.length,
                        itemBuilder: (context, index) {
                          final city = searchResults[index];
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5.0),
                            child: _buildGlassPanel(
                              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                              backgroundColor: _currentDisplayedCity == city ? Colors.blue.withOpacity(0.3) : Colors.white.withOpacity(0.1),
                              onTap: () {
                                Navigator.pop(context); // Close the modal
                                _fetchWeatherData(city);
                              },
                              child: Text(
                                city,
                                style: GoogleFonts.roboto(fontSize: 18, color: Colors.white),
                              ),
                            ),
                          );
                        },
                      ),
                    )
                        : (searchController.text.isNotEmpty && searchResults.isEmpty) // Show "No cities found" if searched and no results
                        ? Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Text(
                        'No cities found.',
                        style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                        textAlign: TextAlign.center,
                      ),
                    )
                        : Column( // Fallback to predefined cities if no search query
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Other Cities:',
                          style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                        ),
                        const SizedBox(height: 10),
                        SizedBox( // Constrain height for predefined cities list
                          height: 200, // Adjust height as needed
                          child: ListView.builder(
                            shrinkWrap: true,
                            itemCount: _predefinedCities.length,
                            itemBuilder: (context, index) {
                              final city = _predefinedCities[index];
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5.0),
                                child: _buildGlassPanel(
                                  padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                                  backgroundColor: _currentDisplayedCity == city ? Colors.blue.withOpacity(0.3) : Colors.white.withOpacity(0.1),
                                  onTap: () {
                                    Navigator.pop(context); // Close the modal
                                    _fetchWeatherData(city);
                                  },
                                  child: Text(
                                    city,
                                    style: GoogleFonts.roboto(fontSize: 18, color: Colors.white),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Background - Now an AnimatedContainer for smooth gradient transitions
          AnimatedContainer(
            duration: const Duration(milliseconds: 800), // Smooth transition for background
            curve: Curves.easeInOut,
            decoration: BoxDecoration(
              gradient: _weatherData != null
                  ? _getBackgroundGradient(_weatherData!.weatherDescription)
                  : _getBackgroundGradient('default'), // Fallback gradient
            ),
          ),
          // RefreshIndicator for swipe down to refresh
          RefreshIndicator(
            onRefresh: _determinePositionAndFetchWeather, // Re-fetch all data including GPS
            color: Colors.white, // Color of the refresh indicator
            backgroundColor: Colors.blue.withOpacity(0.7),
            child: _isLoading
                ? const Center(
              child: CircularProgressIndicator(
                valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            )
                : _errorMessage != null
                ? Center(
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: _buildGlassPanel(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Error: $_errorMessage',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.roboto(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: _determinePositionAndFetchWeather, // Retry and re-determine location
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.white.withOpacity(0.2),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                            side: BorderSide(color: Colors.white.withOpacity(0.3), width: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                        ),
                        child: Text(
                          'Retry / Get Location',
                          style: GoogleFonts.roboto(color: Colors.white),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Please ensure you have added your OpenWeatherMap API key in main.dart and granted location permissions.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.roboto(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
                : SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(), // Important for RefreshIndicator
              padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 40.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(height: 20),

                  // 1. Location and Time Panel (Top) - Now clickable
                  _buildGlassPanel(
                    padding: const EdgeInsets.symmetric(horizontal: 25.0, vertical: 15.0),
                    onTap: () => _showLocationSelectionModal(context),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _weatherData!.cityName,
                          style: GoogleFonts.roboto(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          // Display current time based on fetched data
                          '${_weatherData!.currentTime.hour.toString().padLeft(2, '0')}:${_weatherData!.currentTime.minute.toString().padLeft(2, '0')} ${(_weatherData!.currentTime.hour < 12) ? 'AM' : 'PM'}',
                          style: GoogleFonts.roboto(
                            fontSize: 18,
                            fontWeight: FontWeight.w400,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  // 2. Weather Vibe Circle (Center)
                  _buildGlassPanel(
                    borderRadius: 100.0,
                    padding: const EdgeInsets.all(40.0),
                    backgroundColor: _getWeatherVibeColor(_weatherData!.weatherDescription),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${_weatherData!.temperature.toStringAsFixed(0)}°C',
                          style: GoogleFonts.roboto(
                            fontSize: 72,
                            fontWeight: FontWeight.w900, // Very bold for main temp
                            color: Colors.white,
                            shadows: [
                              Shadow(
                                blurRadius: 10.0,
                                color: Colors.black.withOpacity(0.3),
                                offset: const Offset(2.0, 2.0),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          _weatherData!.weatherDescription.capitalize(),
                          style: GoogleFonts.roboto(
                            fontSize: 24,
                            fontWeight: FontWeight.w500,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  // 3. Hourly Prediction Carousel (Mocked Data)
                  SizedBox(
                    height: 150,
                    child: _buildGlassPanel(
                      padding: const EdgeInsets.all(10.0),
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: 24, // 24 hours
                        itemBuilder: (context, index) {
                          final hour = (DateTime.now().hour + index) % 24;
                          final temp = _weatherData!.temperature.toInt() + (index % 5) - 2; // Mock temperature based on current
                          IconData weatherIcon;
                          String weatherDesc;

                          if (index % 3 == 0) {
                            weatherIcon = FontAwesomeIcons.cloudSun;
                            weatherDesc = 'Cloudy';
                          } else if (index % 3 == 1) {
                            weatherIcon = FontAwesomeIcons.sun;
                            weatherDesc = 'Sunny';
                          } else {
                            weatherIcon = FontAwesomeIcons.cloudRain;
                            weatherDesc = 'Rain';
                          }

                          return Container(
                            width: 100,
                            margin: const EdgeInsets.symmetric(horizontal: 8.0),
                            child: _buildGlassPanel(
                              borderRadius: 15.0,
                              padding: const EdgeInsets.all(10.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.spaceAround,
                                children: [
                                  Text(
                                    '${hour.toString().padLeft(2, '0')}:00',
                                    style: GoogleFonts.roboto(
                                      fontSize: 14,
                                      color: Colors.white70,
                                    ),
                                  ),
                                  FaIcon(weatherIcon, color: Colors.white, size: 28),
                                  Text(
                                    '$temp°C',
                                    style: GoogleFonts.roboto(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),

                  const SizedBox(height: 30),

                  // 4. Weekly Forecast Panel (Mocked Data)
                  _buildGlassPanel(
                    child: Column(
                      children: [
                        Text(
                          'Weekly Forecast',
                          style: GoogleFonts.roboto(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 15),
                        // Initial 3 days
                        _buildDailyForecastRow('WED', FontAwesomeIcons.cloud, '28° / 15°'),
                        _buildDailyForecastRow('THU', FontAwesomeIcons.sun, '30° / 18°'),
                        _buildDailyForecastRow('FRI', FontAwesomeIcons.cloudRain, '22° / 14°'),
                        // Animated visibility for remaining days
                        AnimatedSize(
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeInOut,
                          child: _showFullWeeklyForecast
                              ? Column(
                            children: [
                              _buildDailyForecastRow('SAT', FontAwesomeIcons.cloudSun, '25° / 16°'),
                              _buildDailyForecastRow('SUN', FontAwesomeIcons.cloud, '23° / 15°'),
                              _buildDailyForecastRow('MON', FontAwesomeIcons.snowflake, '18° / 10°'),
                              _buildDailyForecastRow('TUE', FontAwesomeIcons.sun, '20° / 12°'),
                            ],
                          )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(height: 15),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _showFullWeeklyForecast = !_showFullWeeklyForecast;
                            });
                          },
                          child: _buildGlassPanel(
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                            borderRadius: 15.0,
                            backgroundColor: Colors.white.withOpacity(0.1),
                            child: Text(
                              _showFullWeeklyForecast ? 'Show Less' : 'Show More',
                              style: GoogleFonts.roboto(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),

                  // 5. Individual Glassy Panels (2x2 Grid)
                  GridView.builder(
                    shrinkWrap: true, // Important for nested scroll views
                    physics: const NeverScrollableScrollPhysics(), // Disable grid scrolling
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 20.0, // Spacing between columns
                      mainAxisSpacing: 20.0, // Spacing between rows
                      childAspectRatio: 1.0, // Make items square for circular panels
                    ),
                    itemCount: 4,
                    itemBuilder: (context, index) {
                      switch (index) {
                        case 0: // AQI
                          return _buildCircularGlassPanel(
                            backgroundColor: _getAqiPanelColor(_weatherData!.aqi),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'AQI',
                                  style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${_weatherData!.aqi}',
                                  style: GoogleFonts.roboto(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  _getAqiDescription(_weatherData!.aqi),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.roboto(fontSize: 14, color: Colors.white70),
                                ),
                              ],
                            ),
                          );
                        case 1: // UV Index
                          return _buildCircularGlassPanel(
                            boxShadow: [
                              BoxShadow(
                                color: _getUvIndexGlowColor(_weatherData!.uvIndex),
                                blurRadius: 20.0,
                                spreadRadius: 5.0,
                              ),
                            ],
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'UV INDEX',
                                  style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                                ),
                                const SizedBox(height: 5),
                                FaIcon(FontAwesomeIcons.sun, color: Colors.white, size: 30),
                                const SizedBox(height: 5),
                                Text(
                                  '${_weatherData!.uvIndex}',
                                  style: GoogleFonts.roboto(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  _getUvDescription(_weatherData!.uvIndex),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.roboto(fontSize: 14, color: Colors.white70),
                                ),
                              ],
                            ),
                          );
                        case 2: // Visibility
                          return _buildCircularGlassPanel(
                            backgroundColor: _getVisibilityPanelColor(_weatherData!.visibility),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  'VISIBILITY',
                                  style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${_weatherData!.visibility.toStringAsFixed(1)}',
                                  style: GoogleFonts.roboto(
                                    fontSize: 36,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                Text(
                                  'km',
                                  style: GoogleFonts.roboto(fontSize: 14, color: Colors.white70),
                                ),
                              ],
                            ),
                          );
                        case 3: // Humidity
                          return _buildCircularGlassPanel(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      'HUMIDITY',
                                      style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                                    ),
                                    const SizedBox(height: 5),
                                    FaIcon(FontAwesomeIcons.droplet, color: Colors.white, size: 30),
                                    const SizedBox(height: 5),
                                    Text(
                                      '${_weatherData!.humidity}%',
                                      style: GoogleFonts.roboto(
                                        fontSize: 36,
                                        fontWeight: FontWeight.bold,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                // Simple condensation effect (more drops with higher humidity)
                                Positioned.fill(
                                  child: Opacity(
                                    opacity: _weatherData!.humidity / 100 * 0.6, // Max opacity 60%
                                    child: IgnorePointer(
                                      child: Container(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            begin: Alignment.topLeft,
                                            end: Alignment.bottomRight,
                                            colors: [
                                              Colors.white.withOpacity(0.0),
                                              Colors.white.withOpacity(0.1 * (_weatherData!.humidity / 100)),
                                              Colors.white.withOpacity(0.2 * (_weatherData!.humidity / 100)),
                                            ],
                                            stops: const [0.0, 0.5, 1.0],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        default:
                          return Container(); // Should not happen
                      }
                    },
                  ),
                  const SizedBox(height: 40),

                  // Sunrise and Sunset Panel (remains as a rectangular panel)
                  _buildGlassPanel(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SUNRISE & SUNSET',
                          style: GoogleFonts.roboto(fontSize: 16, color: Colors.white70),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Column(
                              children: [
                                const FaIcon(FontAwesomeIcons.sun, color: Colors.white, size: 28),
                                const SizedBox(height: 5),
                                Text(
                                  '${_weatherData!.sunrise.hour.toString().padLeft(2, '0')}:${_weatherData!.sunrise.minute.toString().padLeft(2, '0')} AM',
                                  style: GoogleFonts.roboto(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            Column(
                              children: [
                                const FaIcon(FontAwesomeIcons.moon, color: Colors.white, size: 28),
                                const SizedBox(height: 5),
                                Text(
                                  '${_weatherData!.sunset.hour.toString().padLeft(2, '0')}:${_weatherData!.sunset.minute.toString().padLeft(2, '0')} PM',
                                  style: GoogleFonts.roboto(
                                    fontSize: 24,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 15),
                        // Horizon Line Graph (Simplified)
                        SizedBox(
                          height: 80,
                          child: CustomPaint(
                            painter: HorizonGraphPainter(),
                            child: Container(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper for daily forecast row
  Widget _buildDailyForecastRow(String day, IconData icon, String tempRange) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              day,
              style: GoogleFonts.roboto(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
          Expanded(
            flex: 1,
            child: FaIcon(icon, color: Colors.white, size: 24),
          ),
          Expanded(
            flex: 2,
            child: Text(
              tempRange,
              textAlign: TextAlign.right,
              style: GoogleFonts.roboto(
                fontSize: 18,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Helper for AQI description
  String _getAqiDescription(int aqi) {
    if (aqi <= 50) return 'Good';
    if (aqi <= 100) return 'Moderate';
    if (aqi <= 150) return 'Unhealthy for Sensitive Groups';
    if (aqi <= 200) return 'Unhealthy';
    if (aqi <= 300) return 'Very Unhealthy';
    return 'Hazardous';
  }

  // Helper for UV description
  String _getUvDescription(int uvIndex) {
    if (uvIndex <= 2) return 'Low';
    if (uvIndex <= 5) return 'Moderate';
    if (uvIndex <= 7) return 'High';
    if (uvIndex <= 10) return 'Very High';
    return 'Extreme';
  }
}

// Custom Painter for Horizon Graph
class HorizonGraphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withOpacity(0.7)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.orange.withOpacity(0.3),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

    final path = Path();
    // Simulate a simple curve for the sun's path
    path.moveTo(0, size.height * 0.8); // Start at left-bottom
    path.quadraticBezierTo(
      size.width * 0.5,
      size.height * 0.1, // Peak
      size.width,
      size.height * 0.8, // End at right-bottom
    );

    canvas.drawPath(path, paint);

    // Draw a filled area below the curve
    final fillPath = Path.from(path);
    fillPath.lineTo(size.width, size.height);
    fillPath.lineTo(0, size.height);
    fillPath.close();
    canvas.drawPath(fillPath, fillPaint);

    // Current time indicator (mocked to be halfway)
    final currentPoint = Offset(size.width * 0.5, size.height * 0.1); // Mock current position
    final currentPointPaint = Paint()
      ..color = Colors.amberAccent
      ..style = PaintingStyle.fill;
    canvas.drawCircle(currentPoint, 8.0, currentPointPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return false; // Only repaint if data changes
  }
}

// Extension to capitalize first letter of a string
extension StringExtension on String {
  String capitalize() {
    if (isEmpty) return this;
    return "${this[0].toUpperCase()}${substring(1)}";
  }
}
