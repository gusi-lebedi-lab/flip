// Один исходник для Flip, Automator и автономной страницы.
function flip(text, pc) {
    const abc = "qwertyuiop[]asdfghjkl;'zxcvbnm,." +
                'QWERTYUIOP{}ASDFGHJKL:"ZXCVBNM<>' +
                '@#$%^&*' + '`~§±' + '\\|/?';
    const rus = 'йцукенгшщзхъфывапролджэячсмитьбю' +
                'ЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ' +
                (pc ? '"№;%:?*ёЁёЁ\\/.,' : '"№%:,.;][><ёЁ/?');
    function convert(word, reverse) {
        const from = reverse ? rus : abc;
        const to = reverse ? abc : rus;
        return word.replace(/./g, function(c) {
            if (!reverse && /[‘’]/.test(c)) c = "'";
            if (!reverse && /[“”]/.test(c)) c = '"';
            if (reverse && pc && c === 'Ë') c = 'Ё';
            const i = from.indexOf(c);
            return i < 0 ? c : to[i];
        });
    }

    // Не учитываем адреса, числа и пунктуацию при выборе направления.
    function protectedToken(s) {
        if (/(?:[a-z][a-z0-9+.-]{0,15}:\/\/|www\.|@[^\s@]+\.|^@[\wа-яё])/i.test(s)) return true;
        // Адрес без протокола. Две части домена достаточно искать у последней точки.
        if (/(?:^|[^a-zа-яё0-9-])[a-zа-яё0-9-]{1,63}\.(?:[a-z]{3,63}|ru|io|me|ai|co|by|us|su|tv|uk|de|kz|рф|xn--[a-z0-9-]+)(?:[^a-zа-яё0-9-]|$)/i.test(s)) return true;
        return !/[a-zа-яёË]/i.test(s) && !/[‘’“”]/.test(s);
    }
    const parts = text.split(/(\s+)/);
    let en = false, ru = false;
    const skip = parts.map(function(s) {
        if (protectedToken(s)) return true;
        if (/[a-z‘’“”]/i.test(s)) en = true;
        if (/[а-яёË]/i.test(s)) ru = true;
        return false;
    });
    if (!en && !ru) return text;

    // В смешанном тексте меняем только слова с признаками ошибочной раскладки.
    function plausibleFix(word, candidate, reverse) {
        const clean = candidate.toLowerCase().replace(/^[^a-zа-яё]+|[^a-zа-яё]+$/g, '');
        if (/^(привет|мир|как|дела|спасибо|пока|тест|хорошо|всем|тебя|давай|сегодня|завтра|вечером|письмо|текст|встреча|встречаемся|это|проверка|добрый|день|утро|hello|world|how|are|you|test|thanks|thank|good|morning|hi|meeting|today|tomorrow)$/.test(clean)) return true;
        if (clean.length < 4 || /^[A-ZА-ЯЁ]+$/.test(word)) return false;
        return reverse
            ? /[бвгджзйклмнпрстфхцчшщьъ]{5}/i.test(word) && /[aeiouy]/i.test(clean)
            : /[bcdfghjklmnpqrstvwxz]{5}/i.test(word) && /[аеёиоуыэюя]/i.test(clean);
    }
    return parts.map(function(s, i) {
        if (skip[i]) return s;
        const reverse = /[а-яёË]/i.test(s);
        if (reverse && /[a-z]/i.test(s)) return s;
        return s.replace(/\d+(?:[.,:/-]\d+)*%?|\.{3,}|[^\d]+/g, function(chunk) {
            if (/^\d/.test(chunk)) return chunk;
            return chunk.split(/(\.{3,})/).map(function(word) {
                if (!/[a-zа-яёË‘’“”]/i.test(word)) return word;
                // Сохраняем обычную запятую после узнаваемого слова.
                if (!reverse && /,$/.test(word)) {
                    const stem = word.slice(0, -1);
                    const fixed = convert(stem, false);
                    if (plausibleFix(stem, fixed, false)) return fixed + ',';
                }
                const candidate = convert(word, reverse);
                return en && ru && !plausibleFix(word, candidate, reverse) ? word : candidate;
            }).join('');
        });
    }).join('');
}
