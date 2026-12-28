import Foundation

/// Caractéristique Bluetooth « Heart Rate Measurement » (0x2A37).
public enum HeartRatePacket {
    /// Nil si le paquet est tronqué, si le capteur signale qu'il n'est pas porté, ou si la valeur est nulle.
    public static func bpm(_ data: [UInt8]) -> Int? {
        guard let flags = data.first else { return nil }
        // Bit 2 : détection de contact gérée ; bit 1 : contact détecté.
        if flags & 0b100 != 0, flags & 0b010 == 0 { return nil }
        let value: Int
        if flags & 1 == 0 {
            guard data.count >= 2 else { return nil }
            value = Int(data[1])
        } else {
            guard data.count >= 3 else { return nil }
            value = Int(data[1]) | Int(data[2]) << 8
        }
        return value > 0 ? value : nil
    }
}

public enum Sleep {
    /// Durée totale sans compter deux fois les périodes qui se chevauchent (plusieurs sources).
    public static func duration(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var coveredUntil = Date.distantPast
        for interval in intervals.sorted(by: { $0.start < $1.start }) where interval.end > coveredUntil {
            total += interval.end.timeIntervalSince(max(interval.start, coveredUntil))
            coveredUntil = interval.end
        }
        return total
    }
}
