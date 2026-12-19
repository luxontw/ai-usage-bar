// Location and weather downloads.

import CoreLocation
import Foundation

/// Location from Location Services (falls back to an IP-based guess) and weather from Open-Meteo.
/// Create and call it on the main thread.
final class WeatherProvider: NSObject, CLLocationManagerDelegate {
    private var manager: CLLocationManager?
    private var lastLocation: CLLocation?
    private var placeName: String?
    private var waiting: [(CLLocation?) -> Void] = []
    private var timeoutWork: DispatchWorkItem?
    private let geocoder = CLGeocoder()
    private let queue = DispatchQueue(label: "aiusagebar.weather")

    /// The completion runs on the main thread.
    func fetch(_ completion: @escaping (Result<WeatherSnapshot, Error>) -> Void) {
        currentLocation { [weak self] location in
            guard let self = self else { return }
            let place = self.placeName
            self.queue.async {
                let result = WeatherProvider.fetchWeather(location: location, place: place)
                DispatchQueue.main.async {
                    completion(result)
                }
            }
        }
    }

    private func currentLocation(_ callback: @escaping (CLLocation?) -> Void) {
        if manager == nil {
            let newManager = CLLocationManager()
            newManager.delegate = self
            newManager.desiredAccuracy = kCLLocationAccuracyKilometer
            manager = newManager
        }
        guard let manager = manager else {
            callback(nil)
            return
        }
        let status = manager.authorizationStatus
        if status == .denied || status == .restricted {
            callback(nil)
            return
        }
        if let location = lastLocation, Date().timeIntervalSince(location.timestamp) < 30 * 60 {
            callback(location)
            return
        }
        waiting.append(callback)
        guard waiting.count == 1 else { return }
        if status == .notDetermined {
            manager.requestWhenInUseAuthorization()
        } else {
            manager.requestLocation()
        }
        let work = DispatchWorkItem { [weak self] in
            self?.finish(nil)
        }
        timeoutWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 25, execute: work)
    }

    private func finish(_ location: CLLocation?) {
        timeoutWork?.cancel()
        timeoutWork = nil
        let callbacks = waiting
        waiting = []
        for callback in callbacks { callback(location) }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        logLine("location authorization status: \(status.rawValue)")
        if status == .denied || status == .restricted {
            finish(nil)
        } else if status != .notDetermined, !waiting.isEmpty {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        lastLocation = location
        // Look up the place name before the weather is fetched, so the first reading already has it.
        lookUpPlaceName(location) { [weak self] in
            self?.finish(location)
        }
    }

    /// Calls done on the main thread once the place name is known, or after 5 seconds at most.
    private func lookUpPlaceName(_ location: CLLocation, then done: @escaping () -> Void) {
        guard !geocoder.isGeocoding else {
            done()
            return
        }
        var finished = false
        let finishOnce = {
            guard !finished else { return }
            finished = true
            done()
        }
        geocoder.reverseGeocodeLocation(location, preferredLocale: AppLanguage.locale) { [weak self] placemarks, error in
            DispatchQueue.main.async {
                if let placemark = placemarks?.first {
                    self?.placeName = WeatherProvider.cityName(placemark)
                } else {
                    logLine("place name lookup failed: \(error?.localizedDescription ?? "no result")")
                }
                finishOnce()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5, execute: finishOnce)
    }

    /// The city to show: in Taiwan the city or county (臺北市, 新竹市, 宜蘭縣), not the district
    /// that Apple gives as the locality (信義區); elsewhere the locality (大阪市).
    static func cityName(_ placemark: CLPlacemark) -> String? {
        if placemark.isoCountryCode == "TW" {
            return placemark.subAdministrativeArea ?? placemark.administrativeArea ?? placemark.locality
        }
        return placemark.locality ?? placemark.subAdministrativeArea ?? placemark.administrativeArea
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        logLine("location error: \(error.localizedDescription)")
        finish(nil)
    }

    // MARK: Network (background queue)

    struct IPLocation {
        let latitude: Double
        let longitude: Double
        let city: String?
    }

    static func ipLocation() -> IPLocation? {
        for address in ["https://ipapi.co/json/", "https://ipwho.is/"] {
            guard let url = URL(string: address) else { continue }
            let response = HTTP.get(url, headers: ["User-Agent": "AIUsageBar/1.0"], timeout: 10)
            guard response.status == 200, let data = response.data,
                  let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let latitude = number(object["latitude"]),
                  let longitude = number(object["longitude"]) else { continue }
            return IPLocation(latitude: latitude, longitude: longitude, city: object["city"] as? String)
        }
        return nil
    }

    static func fetchWeather(location: CLLocation?, place: String?) -> Result<WeatherSnapshot, Error> {
        let latitude: Double
        let longitude: Double
        var placeName = place
        var source = "Location Services"
        if let location = location {
            latitude = location.coordinate.latitude
            longitude = location.coordinate.longitude
        } else if let guess = ipLocation() {
            latitude = guess.latitude
            longitude = guess.longitude
            placeName = placeName ?? guess.city
            source = "IP address (approximate)"
        } else {
            return .failure(AppError(localized("error.noLocation")))
        }

        guard var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast") else {
            return .failure(AppError(localized("error.badURL")))
        }
        components.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.3f", latitude)),
            URLQueryItem(name: "longitude", value: String(format: "%.3f", longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let url = components.url else { return .failure(AppError(localized("error.badURL"))) }
        let response = HTTP.get(url, headers: ["User-Agent": "AIUsageBar/1.0"])
        guard response.status == 200, let data = response.data,
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let current = object["current"] as? [String: Any],
              let temperature = number(current["temperature_2m"]) else {
            return .failure(AppError(localized("error.weatherFailed", response.status)))
        }
        let code = Int(number(current["weather_code"]) ?? 3)
        let isDay = (number(current["is_day"]) ?? 1) >= 1
        return .success(WeatherSnapshot(temperature: temperature, code: code, isDay: isDay, place: placeName,
                                        fetchedAt: Date(), locationSource: source))
    }
}
