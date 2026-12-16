const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const flip = vm.runInNewContext(fs.readFileSync(__dirname + '/Flip.js', 'utf8') + '\nflip');
const cases = [
    ["K.lb c.lf", "Люди сюда"],
    ['Ghbdtn^ vbh!', 'Привет, мир!'],
    ['Ghbdtn, vbh!', 'Привет, мир!'],
    ['Руддщб цщкдв!', 'Hello, world!'],
    ['Ghbdtn! Rfr ltkf?', 'Привет! Как дела?'],
    ['  Dct\n[jhjiJ 😊  ', '  Все\nхорошО 😊  '],
    ['\\;’.', 'ёжэю'],
    ['руддщ', 'hello'],
    ['Ghbdtn? vbh!', 'Привет, мир!', true],
    ['Руддщб цщкдв!', 'Hello, world!', true],
    ['Ghbdtn/', 'Привет.', true],
    ['Ёж', '~;', true],
    ['Ёж', '|;'],
    ['Привет, Ghbdtn!', 'Привет, Привет!'],
    ['Привет, ghbdtn^ rfr ltkf?', 'Привет, привет, как дела?'],
    ['Hello, Руддщ!', 'Hello, Hello!'],
    ['Привет, Mac! Hello, мир!', 'Привет, Mac! Hello, мир!'],
    ['Ghbdtn... 12:30', 'Привет... 12:30'],
    ['Ghbdtn 100.05% 01.02.2026', 'Привет 100.05% 01.02.2026'],
    ['Ghbdtn! 10:30–12:30', 'Привет! 10:30–12:30'],
    ['Ghbdtn! 👩🏽‍💻', 'Привет! 👩🏽‍💻'],
    ['Ghbdtn! '.repeat(15000), 'Привет! '.repeat(15000)]
];
for (const value of ['', '12:30', '123.45', '...', '23,50', '+7 (999) 123-45-67', '12/08/26', '1:2', '😊']) {
    cases.push([value, value]);
}
for (const address of ['https://example.com/q?a=x&b=2', 'www.example.org', 'example.design',
    'пример.рф', 'name+foo@example.io', 'test@example.co.uk', 'https://пример.рф/путь', '@example']) {
    cases.push(['Ghbdtn! ' + address, 'Привет! ' + address]);
    cases.push(['Руддщ ' + address, 'Hello ' + address]);
}
for (const [input, expected, pc] of cases) assert.equal(flip(input, pc), expected);
console.log(cases.length + ' checks passed');
