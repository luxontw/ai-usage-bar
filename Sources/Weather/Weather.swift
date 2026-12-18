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
        case 0: return "晴"
        case 1: return "大致晴朗"
        case 2: return "局部多雲"
        case 3: return "陰天"
        case 45, 48: return "有霧"
        case 51, 53, 55, 56, 57: return "毛毛雨"
        case 61, 63, 66: return "下雨"
        case 65, 67: return "大雨"
        case 71, 73, 75, 77: return "下雪"
        case 80, 81: return "陣雨"
        case 82: return "強陣雨"
        case 85, 86: return "陣雪"
        case 95, 96, 99: return "雷雨"
        default: return "多雲"
        }
    }
}
