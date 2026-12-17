import Foundation

public enum OutageSource: String, Codable, CaseIterable, Sendable {
    case yasnoKyiv = "yasno-kyiv"
    case yasnoDnipro = "yasno-dnipro"
    case kyivRegion = "kyiv-region"
    case odesa = "odesa"
    case vinnytsia = "vinnytsia"
    case poltava = "poltava"
    case cherkasy = "cherkasy"
    case chernihiv = "chernihiv"
    case kharkiv = "kharkiv"
    case khmelnytskyi = "khmelnytskyi"
    case lviv = "lviv"
    case prykarpattia = "prykarpattia"
    case rivne = "rivne"
    case ternopil = "ternopil"
    case zakarpattia = "zakarpattia"
    case zaporizhzhia = "zaporizhzhia"
    case zhytomyr = "zhytomyr"
    case unsupported = "unsupported"

    public var operatorNameUk: String {
        switch self {
        case .yasnoKyiv: return "Yasno"
        case .yasnoDnipro: return "Yasno (ДнЕМ)"
        case .kyivRegion: return "ДТЕК КРЕМ"
        case .odesa: return "ДТЕК ОЕМ"
        case .vinnytsia: return "Вінницяобленерго"
        case .poltava: return "Полтаваобленерго"
        case .cherkasy: return "Черкасиобленерго"
        case .chernihiv: return "Чернігівобленерго"
        case .kharkiv: return "Харківобленерго"
        case .khmelnytskyi: return "Хмельницькобленерго"
        case .lviv: return "Львівобленерго"
        case .prykarpattia: return "Прикарпаттяобленерго"
        case .rivne: return "Рівнеобленерго"
        case .ternopil: return "Тернопільобленерго"
        case .zakarpattia: return "Закарпаттяобленерго"
        case .zaporizhzhia: return "Запоріжжяобленерго"
        case .zhytomyr: return "Житомиробленерго"
        case .unsupported: return "Обленерго регіону"
        }
    }

    public var hintTextUk: String {
        switch self {
        case .yasnoKyiv, .yasnoDnipro:
            return "Знайдіть її за своєю адресою на сайті або в чатботі: Yasno."
        case .kyivRegion, .odesa:
            return "Знайдіть її за своєю адресою на сайті ДТЕК або в чатботі Telegram/Viber."
        default:
            return "Знайдіть її за своєю адресою на сайті або в чатботі: \(operatorNameUk)."
        }
    }

    public var availableGroups: [String] {
        switch self {
        case .yasnoKyiv:
            return (1...60).map { "\($0).1" }
        case .yasnoDnipro:
            return (1...18).map { "\($0).1" }
        default:
            var list: [String] = []
            for q in 1...6 {
                list.append("\(q).1")
                list.append("\(q).2")
            }
            return list
        }
    }

    public var feedURL: URL? {
        switch self {
        case .yasnoKyiv:
            return URL(string: "https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/25/dsos/902/planned-outages")
        case .yasnoDnipro:
            return URL(string: "https://app.yasno.ua/api/blackout-service/public/shutdowns/regions/3/dsos/301/planned-outages")
        case .kyivRegion:
            return URL(string: "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/kyiv-region.json")
        case .odesa:
            return URL(string: "https://raw.githubusercontent.com/uapowerguardkit/outage-data-ua/main/data/odesa.json")
        case .vinnytsia:
            return URL(string: "https://raw.githubusercontent.com/vn-progr/gpv-voe-vinnytsia/main/data/Vinnytsiaoblenerho.json")
        case .poltava:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Poltavaoblenergo.json")
        case .cherkasy:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Cherkasyoblenergo.json")
        case .chernihiv:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Chernihivoblenergo.json")
        case .kharkiv:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Kharkivoblenerho.json")
        case .khmelnytskyi:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Khmelnytskoblenerho.json")
        case .lviv:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Lvivoblenerho.json")
        case .prykarpattia:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Prykarpattiaoblenerho.json")
        case .rivne:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Rivneoblenergo.json")
        case .ternopil:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Ternopiloblenerho.json")
        case .zakarpattia:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Zakarpattiaoblenergo.json")
        case .zaporizhzhia:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Zaporizhzhiaoblenergo.json")
        case .zhytomyr:
            return URL(string: "https://raw.githubusercontent.com/yaroslav2901/OE_OUTAGE_DATA/main/data/Zhytomyroblenergo.json")
        case .unsupported:
            return nil
        }
    }

    public var isHourlyFeed: Bool {
        switch self {
        case .yasnoKyiv, .yasnoDnipro, .unsupported:
            return false
        default:
            return true
        }
    }
}

public struct UkraineCityItem: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let oblast: String
    public let source: OutageSource

    public init(name: String, oblast: String, source: OutageSource) {
        self.id = "\(name)-\(oblast)"
        self.name = name
        self.oblast = oblast
        self.source = source
    }
}

public struct UkraineOblastOption: Identifiable, Hashable, Sendable {
    public let id: String
    public let oblast: String
    public let source: OutageSource
}

public enum UkraineCatalog {
    public static let oblasts: [UkraineOblastOption] = [
        UkraineOblastOption(id: "kyiv", oblast: "м. Київ", source: .yasnoKyiv),
        UkraineOblastOption(id: "kyiv-reg", oblast: "Київська область", source: .kyivRegion),
        UkraineOblastOption(id: "kharkiv", oblast: "Харківська область", source: .kharkiv),
        UkraineOblastOption(id: "odesa", oblast: "Одеська область", source: .odesa),
        UkraineOblastOption(id: "dnipro", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineOblastOption(id: "lviv", oblast: "Львівська область", source: .lviv),
        UkraineOblastOption(id: "zaporizhzhia", oblast: "Запорізька область", source: .zaporizhzhia),
        UkraineOblastOption(id: "vinnytsia", oblast: "Вінницька область", source: .vinnytsia),
        UkraineOblastOption(id: "poltava", oblast: "Полтавська область", source: .poltava),
        UkraineOblastOption(id: "chernihiv", oblast: "Чернігівська область", source: .chernihiv),
        UkraineOblastOption(id: "cherkasy", oblast: "Черкаська область", source: .cherkasy),
        UkraineOblastOption(id: "zhytomyr", oblast: "Житомирська область", source: .zhytomyr),
        UkraineOblastOption(id: "khmelnytskyi", oblast: "Хмельницька область", source: .khmelnytskyi),
        UkraineOblastOption(id: "ivano-frankivsk", oblast: "Івано-Франківська область", source: .prykarpattia),
        UkraineOblastOption(id: "rivne", oblast: "Рівненська область", source: .rivne),
        UkraineOblastOption(id: "ternopil", oblast: "Тернопільська область", source: .ternopil),
        UkraineOblastOption(id: "zakarpattia", oblast: "Закарпатська область", source: .zakarpattia),
        UkraineOblastOption(id: "volyn", oblast: "Волинська область", source: .unsupported),
        UkraineOblastOption(id: "sumy", oblast: "Сумська область", source: .unsupported),
        UkraineOblastOption(id: "kirovohrad", oblast: "Кіровоградська область", source: .unsupported),
        UkraineOblastOption(id: "mykolaiv", oblast: "Миколаївська область", source: .unsupported),
        UkraineOblastOption(id: "kherson", oblast: "Херсонська область", source: .unsupported),
        UkraineOblastOption(id: "chernivtsi", oblast: "Чернівецька область", source: .unsupported),
        UkraineOblastOption(id: "donetsk", oblast: "Донецька область", source: .unsupported)
    ]

    public static let cities: [UkraineCityItem] = [
        // Столиця та найбільші міста
        UkraineCityItem(name: "Київ", oblast: "Столиця", source: .yasnoKyiv),
        UkraineCityItem(name: "Харків", oblast: "Харківська область", source: .kharkiv),
        UkraineCityItem(name: "Одеса", oblast: "Одеська область", source: .odesa),
        UkraineCityItem(name: "Дніпро", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Львів", oblast: "Львівська область", source: .lviv),
        UkraineCityItem(name: "Запоріжжя", oblast: "Запорізька область", source: .zaporizhzhia),
        UkraineCityItem(name: "Вінниця", oblast: "Вінницька область", source: .vinnytsia),
        UkraineCityItem(name: "Полтава", oblast: "Полтавська область", source: .poltava),
        UkraineCityItem(name: "Чернігів", oblast: "Чернігівська область", source: .chernihiv),
        UkraineCityItem(name: "Черкаси", oblast: "Черкаська область", source: .cherkasy),
        UkraineCityItem(name: "Житомир", oblast: "Житомирська область", source: .zhytomyr),
        UkraineCityItem(name: "Хмельницький", oblast: "Хмельницька область", source: .khmelnytskyi),
        UkraineCityItem(name: "Івано-Франківськ", oblast: "Івано-Франківська область", source: .prykarpattia),
        UkraineCityItem(name: "Рівне", oblast: "Рівненська область", source: .rivne),
        UkraineCityItem(name: "Тернопіль", oblast: "Тернопільська область", source: .ternopil),
        UkraineCityItem(name: "Ужгород", oblast: "Закарпатська область", source: .zakarpattia),
        UkraineCityItem(name: "Луцьк", oblast: "Волинська область", source: .unsupported),
        UkraineCityItem(name: "Суми", oblast: "Сумська область", source: .unsupported),
        UkraineCityItem(name: "Кропивницький", oblast: "Кіровоградська область", source: .unsupported),
        UkraineCityItem(name: "Миколаїв", oblast: "Миколаївська область", source: .unsupported),
        UkraineCityItem(name: "Херсон", oblast: "Херсонська область", source: .unsupported),
        UkraineCityItem(name: "Чернівці", oblast: "Чернівецька область", source: .unsupported),

        // Київська область
        UkraineCityItem(name: "Біла Церква", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Бровари", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Бориспіль", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Ірпінь", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Буча", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Вишгород", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Вишневе", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Васильків", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Фастів", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Обухів", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Переяслав", oblast: "Київська область", source: .kyivRegion),
        UkraineCityItem(name: "Славутич", oblast: "Київська область", source: .kyivRegion),

        // Інші популярні міста по областях
        UkraineCityItem(name: "Жмеринка", oblast: "Вінницька область", source: .vinnytsia),
        UkraineCityItem(name: "Могилів-Подільський", oblast: "Вінницька область", source: .vinnytsia),
        UkraineCityItem(name: "Хмільник", oblast: "Вінницька область", source: .vinnytsia),
        UkraineCityItem(name: "Кременчук", oblast: "Полтавська область", source: .poltava),
        UkraineCityItem(name: "Горішні Плавні", oblast: "Полтавська область", source: .poltava),
        UkraineCityItem(name: "Миргород", oblast: "Полтавська область", source: .poltava),
        UkraineCityItem(name: "Лубни", oblast: "Полтавська область", source: .poltava),
        UkraineCityItem(name: "Кривий Ріг", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Камʼянське", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Нікополь", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Павлоград", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Самар", oblast: "Дніпропетровська область", source: .yasnoDnipro),
        UkraineCityItem(name: "Чорноморськ", oblast: "Одеська область", source: .odesa),
        UkraineCityItem(name: "Ізмаїл", oblast: "Одеська область", source: .odesa),
        UkraineCityItem(name: "Білгород-Дністровський", oblast: "Одеська область", source: .odesa),
        UkraineCityItem(name: "Південне", oblast: "Одеська область", source: .odesa),
        UkraineCityItem(name: "Дрогобич", oblast: "Львівська область", source: .lviv),
        UkraineCityItem(name: "Стрий", oblast: "Львівська область", source: .lviv),
        UkraineCityItem(name: "Шептицький", oblast: "Львівська область", source: .lviv),
        UkraineCityItem(name: "Трускавець", oblast: "Львівська область", source: .lviv),
        UkraineCityItem(name: "Умань", oblast: "Черкаська область", source: .cherkasy),
        UkraineCityItem(name: "Сміла", oblast: "Черкаська область", source: .cherkasy),
        UkraineCityItem(name: "Золотоноша", oblast: "Черкаська область", source: .cherkasy),
        UkraineCityItem(name: "Ніжин", oblast: "Чернігівська область", source: .chernihiv),
        UkraineCityItem(name: "Прилуки", oblast: "Чернігівська область", source: .chernihiv),
        UkraineCityItem(name: "Бердичів", oblast: "Житомирська область", source: .zhytomyr),
        UkraineCityItem(name: "Коростень", oblast: "Житомирська область", source: .zhytomyr),
        UkraineCityItem(name: "Звягель", oblast: "Житомирська область", source: .zhytomyr),
        UkraineCityItem(name: "Камʼянець-Подільський", oblast: "Хмельницька область", source: .khmelnytskyi),
        UkraineCityItem(name: "Шепетівка", oblast: "Хмельницька область", source: .khmelnytskyi),
        UkraineCityItem(name: "Коломия", oblast: "Івано-Франківська область", source: .prykarpattia),
        UkraineCityItem(name: "Калуш", oblast: "Івано-Франківська область", source: .prykarpattia),
        UkraineCityItem(name: "Яремче", oblast: "Івано-Франківська область", source: .prykarpattia),
        UkraineCityItem(name: "Дубно", oblast: "Рівненська область", source: .rivne),
        UkraineCityItem(name: "Вараш", oblast: "Рівненська область", source: .rivne),
        UkraineCityItem(name: "Чортків", oblast: "Тернопільська область", source: .ternopil),
        UkraineCityItem(name: "Кременець", oblast: "Тернопільська область", source: .ternopil),
        UkraineCityItem(name: "Мукачево", oblast: "Закарпатська область", source: .zakarpattia),
        UkraineCityItem(name: "Хуст", oblast: "Закарпатська область", source: .zakarpattia),
        UkraineCityItem(name: "Лозова", oblast: "Харківська область", source: .kharkiv),
        UkraineCityItem(name: "Чугуїв", oblast: "Харківська область", source: .kharkiv),
        UkraineCityItem(name: "Ковель", oblast: "Волинська область", source: .unsupported),
        UkraineCityItem(name: "Олександрія", oblast: "Кіровоградська область", source: .unsupported),
        UkraineCityItem(name: "Конотоп", oblast: "Сумська область", source: .unsupported),
        UkraineCityItem(name: "Шостка", oblast: "Сумська область", source: .unsupported),
        UkraineCityItem(name: "Краматорськ", oblast: "Донецька область", source: .unsupported),
        UkraineCityItem(name: "Словʼянськ", oblast: "Донецька область", source: .unsupported)
    ]
}
