/// Un superset est une suite d'exercices consécutifs portant le même numéro de groupe.
public enum Superset {
    /// `links[i]` vaut true si l'exercice i est enchaîné avec le suivant.
    public static func links(_ groups: [Int?]) -> [Bool] {
        groups.indices.map { i in
            i + 1 < groups.count && groups[i] != nil && groups[i] == groups[i + 1]
        }
    }

    public static func groups(fromLinks links: [Bool]) -> [Int?] {
        var result = [Int?](repeating: nil, count: links.count)
        var next = 0
        for i in links.indices.dropLast() where links[i] {
            if result[i] == nil {
                next += 1
                result[i] = next
            }
            result[i + 1] = result[i]
        }
        return result
    }

    /// Après un déplacement ou une suppression : dissout les groupes qui ne se suivent plus.
    public static func normalize(_ groups: [Int?]) -> [Int?] {
        self.groups(fromLinks: links(groups))
    }

    /// Faut-il lancer le repos après la série `setIndex` de l'exercice `index` ?
    /// Dans un superset : seulement si aucun exercice suivant du groupe n'a la même série à faire.
    public static func startsRest(
        afterExercise index: Int, setIndex: Int, groups: [Int?], setCounts: [Int]
    ) -> Bool {
        let links = links(groups)
        var i = index
        while links[i] {
            i += 1
            if setCounts[i] > setIndex { return false }
        }
        return true
    }
}
