// Run with: osascript -l JavaScript ZLTApp/Tests/web_parser_test.js \
//           "$PWD/ZLTApp/Resources/router/web/index.html"
// The page's parser lives inside index.html, so this loads the real script with
// a tiny DOM stub and tests the same functions the phone page uses.

function run(argv) {
    ObjC.import('Foundation');
    if (!argv[0]) throw new Error('Pass the path to index.html');
    var html = ObjC.unwrap(
        $.NSString.stringWithContentsOfFileEncodingError(
            argv[0], $.NSUTF8StringEncoding, null));
    var match = html.match(/<script>([\s\S]*?)<\/script>/);
    if (!match) throw new Error('No script found in index.html');

    function el() {
        return {
            classList: { add: function () {}, remove: function () {}, toggle: function () {} },
            style: {},
            value: '',
            innerHTML: '',
            textContent: '',
            placeholder: '',
            disabled: false,
            onclick: null,
            addEventListener: function () {},
            querySelector: function () { return el(); },
            appendChild: function () {},
            focus: function () {},
            select: function () {}
        };
    }
    var document = {
        getElementById: function () { return el(); },
        createElement: function () { return el(); },
        addEventListener: function () {}
    };
    var window = { __ZLT_TEST__: true };
    globalThis.window = window;
    globalThis.document = document;
    globalThis.atob = function (input) {
        var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
        var clean = String(input).replace(/[^A-Za-z0-9+/=]/g, '');
        var out = '';
        var i = 0;
        while (i < clean.length) {
            var a = chars.indexOf(clean.charAt(i++) || '=');
            var b = chars.indexOf(clean.charAt(i++) || '=');
            var c = chars.indexOf(clean.charAt(i++) || '=');
            var d = chars.indexOf(clean.charAt(i++) || '=');
            var n = (a << 18) | (b << 12) | ((c < 0 ? 0 : c) << 6) | (d < 0 ? 0 : d);
            out += String.fromCharCode((n >> 16) & 255);
            if (c >= 0) out += String.fromCharCode((n >> 8) & 255);
            if (d >= 0) out += String.fromCharCode(n & 255);
        }
        return out;
    };
    eval(match[1]);

    var P = window.ZLTParse;
    if (!P) throw new Error('Parser functions were not exposed');
    var passes = 0;
    function check(cond, message) {
        if (cond) { passes += 1; }
        else { throw new Error('FAIL: ' + message); }
    }

    var stopped = {awg:{on:0}, sb:{on:0}, wanted:0};
    check(P.powerState(stopped,'configs').action === 'vpn_on' && P.powerState(stopped,'configs').engine === 'awg', 'configs select AWG only when off');
    check(P.powerState(stopped,'links').action === 'vpn_on' && P.powerState(stopped,'links').engine === 'sb', 'links select sing-box only when off');
    check(P.powerState({awg:{on:1}},'links').action === 'vpn_off', 'AWG Off ignores the open tab');
    check(P.powerState({sb:{on:1}},'configs').action === 'vpn_off', 'Links Off ignores the open tab');
    check(P.powerState({wanted:1},'links').action === 'vpn_off', 'failed wanted tunnel can be stopped');
    check(!P.powerState({wanted:1},'links').on, 'wanted does not claim connected');
    check(P.powerState({sb:{on:1,routed:0}},'configs').action === 'vpn_off' &&
          !P.powerState({sb:{on:1,routed:0}},'configs').on, 'unrouted daemon is stoppable but not connected');
    check(P.powerState({awg:{on:1},sb:{on:1}},'links').action === 'vpn_off', 'both daemons use global Off');

    var shadowrocket = 'vless://YXV0bzoxMTExMTExMS0yMjIyLTQzMzMtODQ0NC01NTU1NTU1NTU1NTVAbm9kZS11czEuZXhhbXBsZS5jb206NDQz?remarks=%F0%9F%87%BA%F0%9F%87%B8%20%D8%A2%D9%85%D8%B1%DB%8C%DA%A9%D8%A7&tls=1&peer=example.com&udp=1&xtls=2&pbk=AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8&sid=0123456789abcdef&fingerprint=firefox';
    var built = P.buildLink(shadowrocket);
    check(!!built, 'Shadowrocket VLESS link built');
    var out = built.config.outbounds[0];
    check(out.type === 'vless', 'type is vless');
    check(out.server === 'node-us1.example.com', 'server decoded');
    check(out.server_port === 443, 'port decoded');
    check(out.uuid === '11111111-2222-4333-8444-555555555555', 'uuid decoded');
    check(out.flow === 'xtls-rprx-vision', 'xtls=2 becomes Vision');
    check(out.tls && out.tls.enabled === true, 'TLS enabled');
    check(out.tls.server_name === 'example.com', 'peer becomes SNI');
    check(out.tls.utls && out.tls.utls.fingerprint === 'firefox', 'fingerprint honoured');
    check(out.tls.reality && out.tls.reality.enabled === true, 'pbk selects Reality');
    check(out.tls.reality.public_key === 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8',
          'public key kept');
    check(out.tls.reality.short_id === '0123456789abcdef', 'short_id kept');
    check(built.name === 'vless-node-us1-example-com',
          'non-Latin remarks falls back to a safe router file name');
    check(!!built.test && built.test.inbounds[0].type === 'mixed',
          'test config is produced');

    var standard = 'vless://11111111-2222-4333-8444-555555555555@example.com:443?security=tls&sni=example.com&fp=chrome&type=ws&path=%2Fws#Standard';
    var std = P.buildLink(standard);
    check(!!std && std.config.outbounds[0].server === 'example.com',
          'standard VLESS still parses');
    check(std.config.outbounds[0].transport.type === 'ws',
          'standard ws transport still parses');

    var utf8 = built && shadowrocket;
    var base64 = '';
    try { base64 = ObjC.unwrap($.NSString.stringWithString(shadowrocket).dataUsingEncoding($.NSUTF8StringEncoding).base64EncodedStringWithOptions(0)); }
    catch (e) { throw new Error('Could not base64-encode test fixture'); }
    var sub = P.parseSubscription(base64);
    check(sub.length === 1 && sub[0].raw === shadowrocket,
          'base64 subscription decodes');
    var plain = P.parseSubscription(shadowrocket + '\n' + standard);
    check(plain.length === 2, 'plain subscription parses both links');
    check(P.parseSubscription('not a subscription').length === 0,
          'junk subscription yields no links');

    var F = window.ZLTFlags;
    if (!F) throw new Error('Flag helper was not exposed');
    check(F.info('🇺🇸 آمریکا', 'node-us1.example.com').flag === '🇺🇸',
          'flag already in the label is kept');
    check(F.info('Node 1', 'node.de.example.com').flag === '🇩🇪',
          'hostname token gives DE flag');
    check(F.info('آلمان', 'example.com').flag === '🇩🇪',
          'Persian country name gives flag');
    check(F.info('AmneziaVPN', '45.155.125.63:443').flag === '',
          'unknown country gets the neutral badge');

    return 'Web parser tests: ' + passes + ' passed, 0 failed';
}
