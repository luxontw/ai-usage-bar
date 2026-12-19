// Weather reading and the Open-Meteo (WMO) weather codes.

import Foundation

struct WeatherSnapshot: Codable {
    var temperature: Double
    var code: Int
    var isDay: Bool
    var place: String?
    var fetchedAt: Date
    var locationSource: String
}

enum Weather {
    /// SF Symbol for an Open-Meteo (WMO) weather code.
    static func symbolName(code: Int, isDay: Bool) -> String {
        switch code {
        case 0: return isDay ? "sun.max.fill" : "moon.stars.fill"
        case 1: return isDay ? "sun.max.fill" : "moon.fill"
        case 2: return isDay ? "cloud.sun.fill" : "cloud.moon.fill"
        case 3: return "cloud.fill"
        case 45, 48: return "cloud.fog.fill"
        case 51, 53, 55, 56, 57: return "cloud.drizzle.fill"
        case 61, 63, 66: return "cloud.rain.fill"
        case 65, 67, 82: return "cloud.heavyrain.fill"
        case 71, 73, 75, 77, 85, 86: return "cloud.snow.fill"
        case 80, 81: return isDay ? "cloud.sun.rain.fill" : "cloud.moon.rain.fill"
        case 95, 96, 99: return "cloud.bolt.rain.fill"
        default: return "cloud.fill"
        }
    }

    static func description(code: Int) -> String {
        switch code {
        case 0: return localized("weather.clear")
        case 1: return localized("weather.mainlyClear")
        case 2: return localized("weather.partlyCloudy")
        case 3: return localized("weather.overcast")
        case 45, 48: return localized("weather.fog")
        case 51, 53, 55, 56, 57: return localized("weather.drizzle")
        case 61, 63, 66: return localized("weather.rain")
        case 65, 67: return localized("weather.heavyRain")
        case 71, 73, 75, 77: return localized("weather.snow")
        case 80, 81: return localized("weather.showers")
        case 82: return localized("weather.heavyShowers")
        case 85, 86: return localized("weather.snowShowers")
        case 95, 96, 99: return localized("weather.thunderstorm")
        default: return localized("weather.cloudy")
        }
    }
}
