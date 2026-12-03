<!DOCTYPE html>
<html lang="bn">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">
    <?= csrf_meta() ?>
    <title><?= e($panelTitle) ?> · লগইন — Happy</title>
    <link rel="icon" type="image/jpeg" href="<?= e(asset('images/logo.jpg')) ?>">
    <meta name="theme-color" content="#1A3FD6">
    <link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Hind+Siliguri:wght@400;500;600;700&family=Inter:wght@400;600;700;800&display=swap">
    <style>
        * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
        html, body { margin: 0; min-height: 100%; background: #1A3FD6; }
        body { font-family: "Hind Siliguri", "Noto Sans Bengali", system-ui, sans-serif; color: #121A2B; }
        .num { font-family: Inter, "Hind Siliguri", sans-serif; font-variant-numeric: tabular-nums; }
        .pl { max-width: 430px; min-height: 100vh; min-height: 100dvh; margin: 0 auto; display: flex; flex-direction: column; background: #1A3FD6; }
        .pl-top { padding: max(18px, env(safe-area-inset-top)) 24px 0; text-align: center; color: #fff; }
        .pl-top svg { height: 140px; width: auto; max-width: 100%; display: block; margin: 0 auto; }
        .pl-dots { display: flex; justify-content: center; align-items: center; gap: 6px; margin: 8px 0; font-size: 12px; font-weight: 700; color: rgba(255,255,255,.8); }
        .pl-dots i { display: block; width: 6px; height: 6px; border-radius: 99px; background: rgba(255,255,255,.4); }
        .pl-dots i.on { width: 22px; background: #fff; }
        .pl-top h1 { margin: 8px 0 0; font-size: 28px; font-weight: 800; line-height: 1.25; }
        .pl-top p { margin: 0; font-size: 14px; color: rgba(255,255,255,.85); }
        .pl-sheet { flex: 1; margin-top: 18px; display: flex; flex-direction: column; gap: 14px; padding: 24px 24px max(18px, env(safe-area-inset-bottom)); background: #fff; border-radius: 32px 32px 0 0; box-shadow: 0 -10px 30px -12px rgba(0,0,0,.3); }
        .pl-lb { font-size: 12px; font-weight: 700; letter-spacing: .5px; color: #9AA3B2; margin-bottom: -6px; }
        .pl-box { display: flex; align-items: center; gap: 12px; height: 64px; padding: 0 16px; border-radius: 18px; background: #fff; box-shadow: inset 0 0 0 2.5px #1A3FD6, 0 0 0 5px #EAF0FF; }
        .pl-box.is-bad { box-shadow: inset 0 0 0 2.5px #D92D3A, 0 0 0 5px #FDECEE; }
        .pl-box.is-ok { box-shadow: inset 0 0 0 2.5px #17A34A, 0 0 0 5px #E4F6EC; }
        .pl-cc { font-size: 17px; font-weight: 700; padding-right: 12px; border-right: 1.5px solid #D5DBE5; }
        .pl-n { flex: 1; font-size: 24px; font-weight: 700; letter-spacing: 1px; white-space: nowrap; overflow: hidden; }
        .pl-n s { text-decoration: none; color: #C3C9D4; }
        .pl-tick { display: none; width: 28px; height: 28px; flex: none; border-radius: 99px; background: #17A34A; color: #fff; place-items: center; font: 800 15px Inter, sans-serif; }
        .pl-box.is-ok .pl-tick { display: grid; }
        .pl-err { align-self: flex-start; display: none; align-items: center; gap: 8px; padding: 6px 14px 6px 6px; border-radius: 99px; background: #FDECEE; font-size: 13px; font-weight: 700; color: #D92D3A; margin-top: -4px; }
        .pl-err.on { display: flex; }
        .pl-err b { width: 22px; height: 22px; border-radius: 99px; background: #D92D3A; color: #fff; display: grid; place-items: center; font-size: 13px; }
        .pl-who { display: none; align-items: center; gap: 12px; padding: 10px 12px; border-radius: 18px; background: #F4F6FA; }
        .pl-av { position: relative; width: 46px; height: 46px; flex: none; border-radius: 16px; background: #1A3FD6; color: #fff; display: grid; place-items: center; font-size: 18px; font-weight: 700; }
        .pl-av::after { content: "✓"; position: absolute; right: -4px; bottom: -4px; width: 18px; height: 18px; border-radius: 99px; background: #17A34A; border: 2px solid #fff; font-size: 9px; font-weight: 800; display: grid; place-items: center; }
        .pl-who div { flex: 1; min-width: 0; display: flex; flex-direction: column; }
        .pl-who b { font-size: 15px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
        .pl-who small { font-size: 13px; font-weight: 600; color: #4A5568; }
        .pl-who button { height: 32px; padding: 0 10px; border: 0; border-radius: 10px; background: #EAF1FF; color: #1F5FD6; font: 700 13px inherit; cursor: pointer; }
        .pl-pin { display: none; justify-content: center; gap: 14px; }
        .pl-pin i { width: 58px; height: 62px; border-radius: 18px; background: #fff; border: 1.5px solid #E2E7EF; display: grid; place-items: center; transition: all .15s; }
        .pl-pin i::after { content: ""; width: 8px; height: 8px; border-radius: 99px; background: #D5DBE5; }
        .pl-pin i.cur { border: 2.5px solid #1F5FD6; box-shadow: 0 0 0 5px #EAF1FF; }
        .pl-pin i.cur::after { width: 2px; height: 24px; border-radius: 0; background: #1F5FD6; }
        .pl-pin i.fill { background: #1A3FD6; border-color: #1A3FD6; box-shadow: none; }
        .pl-pin i.fill::after { width: 14px; height: 14px; border-radius: 99px; background: #fff; }
        .pl-pin.is-bad i { background: #FDECEE; border: 2px solid #D92D3A; box-shadow: none; }
        .pl-pin.is-bad i::after { width: 10px; height: 10px; border-radius: 99px; background: rgba(217,45,58,.5); }
        .pl-pad { margin-top: auto; display: grid; grid-template-columns: repeat(3, 1fr); gap: 10px 12px; }
        .pl-k { height: 64px; border: 0; border-radius: 99px; background: #F4F6FA; display: flex; flex-direction: column; align-items: center; justify-content: center; cursor: pointer; color: #121A2B; font-family: inherit; }
        .pl-k:active { background: #E6EAF2; }
        .pl-k b { font: 700 28px/1.05 Inter, sans-serif; }
        .pl-k small { font-size: 11px; font-weight: 600; color: rgba(31,95,214,.55); line-height: 1.1; }
        .pl-k.plain { background: none; font-size: 26px; color: #4A5568; }
        .pl-k.clr { background: none; font-size: 15px; font-weight: 700; color: #D92D3A; }
        .step2 .pl-k { height: 54px; }
        .step2 .pl-k b { font-size: 24px; }
        .pl-go { flex: none; height: 54px; border: 0; border-radius: 16px; font: 700 17px "Hind Siliguri", sans-serif; cursor: pointer; background: #EEF1F6; color: #9AA3B2; }
        .pl-go.on { background: #1A3FD6; color: #fff; box-shadow: 0 12px 24px -10px rgba(26,63,214,.7); }
        .pl-help { align-self: center; font-size: 13px; color: #6B7486; }
        .pl-help b { color: #1A3FD6; }
        .step2 .s1, .s1 { display: block; } .step2 .s1 { display: none; }
        .step2 .pl-who { display: flex; } .step2 .pl-pin { display: flex; }
        .remember { display: none; }
    </style>
</head>
<body>
<div class="pl" id="pl" data-lookup="<?= e($lookup) ?>" data-action="<?= e($action) ?>" data-home="<?= e($home) ?>">
    <div class="pl-top">
        <svg id="plArt" viewBox="0 0 342 170" xmlns="http://www.w3.org/2000/svg"></svg>
        <div class="pl-dots"><i class="on" id="d1"></i><i id="d2"></i><span id="plStep">ধাপ 1/2</span></div>
        <h1 id="plH">স্বাগতম! 👋</h1>
        <p id="plP"><?= e($panelTitle) ?> · আপনার ফোন নম্বর দিন</p>
    </div>
    <div class="pl-sheet">
        <span class="pl-lb s1">মোবাইল নম্বর</span>
        <div class="pl-box s1 num" id="plBox"><span class="pl-cc">🇧🇩 +880</span><span class="pl-n" id="plNum"></span><span class="pl-tick">✓</span></div>
        <div class="pl-who" id="plWho"><span class="pl-av" id="plAv"></span><div><b id="plName"></b><small class="num" id="plPh"></small></div><button type="button" id="plBack">বদলান</button></div>
        <div class="pl-pin" id="plPin"><i></i><i></i><i></i><i></i></div>
        <div class="pl-err" id="plErr"><b>!</b><span id="plErrT"></span></div>
        <div class="pl-pad" id="plPad"></div>
        <button type="button" class="pl-go" id="plGo">নম্বর দিন (0/11)</button>
        <span class="pl-help" id="plHelp">সমস্যা হলে কল করুন <b>হেল্পলাইন</b></span>
    </div>
</div>
<script>
(() => {
    const root = document.getElementById('pl');
    const $ = (id) => document.getElementById(id);
    const BN = '০১২৩৪৫৬৭৮৯';
    const ART = [
        '<circle cx="171" cy="92" r="72" fill="#fff" opacity=".08"/><ellipse cx="171" cy="164" rx="56" ry="6" fill="#163F8F" opacity=".6"/><rect x="128" y="24" width="86" height="138" rx="18" fill="#163F8F"/><rect x="132" y="18" width="78" height="134" rx="16" fill="#0E1730"/><rect x="160" y="23" width="22" height="4" rx="2" fill="#2A3656"/><rect x="138" y="32" width="66" height="112" rx="10" fill="#fff"/><circle cx="171" cy="58" r="12" fill="#EAF1FF"/><path d="M166 54a6 6 0 0 1 10 0M163 64a9 6 0 0 1 16 0" stroke="#1F5FD6" stroke-width="3" fill="none" stroke-linecap="round"/><rect x="144" y="80" width="54" height="16" rx="5" fill="#fff" stroke="#1F5FD6" stroke-width="2"/><g fill="#121A2B"><circle cx="152" cy="88" r="2"/><circle cx="158" cy="88" r="2"/><circle cx="164" cy="88" r="2"/><circle cx="170" cy="88" r="2"/><circle cx="176" cy="88" r="2"/></g><rect x="146" y="112" width="50" height="20" rx="8" fill="#1F5FD6"/><path d="M214 46h56a10 10 0 0 1 10 10v22a10 10 0 0 1-10 10h-34l-12 10v-10h-10a10 10 0 0 1-10-10V56a10 10 0 0 1 10-10z" fill="#FFC83D"/><circle cx="230" cy="67" r="4" fill="#121A2B"/><circle cx="242" cy="67" r="4" fill="#121A2B"/><circle cx="254" cy="67" r="4" fill="#121A2B"/><circle cx="98" cy="112" r="20" fill="#2EB872"/><path d="M89 112l6 6l12-12" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>',
        '<circle cx="171" cy="92" r="72" fill="#fff" opacity=".08"/><ellipse cx="171" cy="164" rx="56" ry="6" fill="#163F8F" opacity=".6"/><rect x="128" y="24" width="86" height="138" rx="18" fill="#163F8F"/><rect x="132" y="18" width="78" height="134" rx="16" fill="#0E1730"/><rect x="160" y="23" width="22" height="4" rx="2" fill="#2A3656"/><rect x="138" y="32" width="66" height="112" rx="10" fill="#fff"/><rect x="153" y="84" width="36" height="30" rx="7" fill="#1F5FD6"/><path d="M161 84v-8a10 10 0 0 1 20 0v8" stroke="#1F5FD6" stroke-width="6" fill="none"/><circle cx="171" cy="98" r="4" fill="#fff"/><rect x="169" y="99" width="4" height="8" rx="2" fill="#fff"/><circle cx="246" cy="62" r="22" fill="#2EB872"/><path d="M236 62l7 7l13-13" stroke="#fff" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/>',
    ];
    let step = 1, phone = '', pin = '', bad = false, busy = false, name = '';

    const fmt = (x) => (x.length > 5 ? x.slice(0, 5) + '-' + x.slice(5) : x);
    const post = async (url, body) => {
        const res = await fetch(url, {
            method: 'POST', credentials: 'same-origin',
            headers: { Accept: 'application/json', 'Content-Type': 'application/json', 'X-Requested-With': 'XMLHttpRequest', 'X-CSRF-TOKEN': document.querySelector('meta[name="csrf-token"]')?.content || '' },
            body: JSON.stringify(body),
        });
        const data = await res.json().catch(() => ({}));
        if (!res.ok || data.ok === false) throw new Error(res.status === 419 ? 'সেশন মেয়াদ শেষ। পেজ রিলোড করুন।' : (data.message || 'কিছু একটা ভুল হয়েছে।'));
        return data;
    };
    const showErr = (t) => { $('plErr').classList.toggle('on', !!t); $('plErrT').textContent = t || ''; };

    function draw() {
        const phoneBad = phone.length >= 2 && !phone.startsWith('01');
        const full = phone.length === 11 && !phoneBad;
        root.classList.toggle('step2', step === 2);
        $('plArt').innerHTML = ART[step - 1];
        $('d1').classList.toggle('on', step === 1);
        $('d2').classList.toggle('on', step === 2);
        $('plStep').textContent = 'ধাপ ' + step + '/2';
        $('plH').textContent = step === 1 ? 'স্বাগতম! 👋' : 'পিন দিন';
        $('plP').textContent = step === 1 ? <?= json_encode($panelTitle . ' · আপনার ফোন নম্বর দিন', JSON_UNESCAPED_UNICODE) ?> : 'আপনার 4 ডিজিটের গোপন পিন';
        $('plHelp').innerHTML = step === 1 ? 'সমস্যা হলে কল করুন <b>হেল্পলাইন</b>' : 'পিন ভুলে গেছেন? <b>হেল্পলাইন</b>';
        const mask = '01XXXXXXXXX', shown = fmt(phone), tmpl = fmt(phone + mask.slice(phone.length));
        $('plNum').innerHTML = shown + '<s>' + tmpl.slice(shown.length) + '</s>';
        $('plBox').className = 'pl-box s1 num' + (phoneBad ? ' is-bad' : full ? ' is-ok' : '');
        $('plName').textContent = name;
        $('plAv').textContent = name ? Array.from(name)[0] : '?';
        $('plPh').textContent = '+880 ' + fmt(phone.slice(1));
        const cells = $('plPin').children;
        for (let i = 0; i < 4; i++) cells[i].className = i < pin.length ? 'fill' : (i === pin.length ? 'cur' : '');
        $('plPin').classList.toggle('is-bad', bad);
        if (step === 1) showErr(phoneBad ? 'নম্বর 01 দিয়ে শুরু হবে' : ($('plErrT').dataset.srv || ''));
        const on = step === 1 ? full : pin.length === 4;
        $('plGo').className = 'pl-go' + (on ? ' on' : '');
        $('plGo').textContent = busy ? (step === 1 ? 'খুঁজছি…' : 'লগইন হচ্ছে…')
            : step === 1 ? (on ? 'পরের ধাপ  →' : 'নম্বর দিন (' + phone.length + '/11)') : (on ? 'লগইন করুন →' : 'পিন দিন (' + pin.length + '/4)');
    }

    async function next() {
        if (busy || phone.length !== 11 || !phone.startsWith('01')) return;
        busy = true; draw();
        try {
            const r = await post(root.dataset.lookup, { phone });
            name = r.name || ''; step = 2; pin = ''; bad = false; showErr('');
        } catch (e) { $('plErrT').dataset.srv = e.message; showErr(e.message); }
        busy = false; draw();
    }
    async function login() {
        if (busy || pin.length < 4) return;
        busy = true; draw();
        try {
            const r = await post(root.dataset.action, { phone, password: pin, remember: 1 });
            location.href = r.redirect || root.dataset.home;
            return;
        } catch (e) { bad = true; pin = ''; showErr(e.message); }
        busy = false; draw();
    }
    function tap(k) {
        if (busy) return;
        $('plErrT').dataset.srv = ''; showErr(''); bad = false;
        if (step === 1) {
            if (k === 'clr') phone = ''; else if (k === 'del') phone = phone.slice(0, -1); else if (phone.length < 11) phone += k;
        } else if (k === 'clr') pin = ''; else if (k === 'del') pin = pin.slice(0, -1); else if (pin.length < 4) pin += k;
        draw();
        if (step === 2 && pin.length === 4) login();
    }

    ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'clr', '0', 'del'].forEach((k) => {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'pl-k' + (k === 'clr' ? ' clr' : k === 'del' ? ' plain' : '');
        b.innerHTML = k === 'clr' ? 'মুছুন' : k === 'del' ? '⌫' : '<b>' + k + '</b><small>' + BN[+k] + '</small>';
        b.setAttribute('aria-label', k);
        b.addEventListener('click', () => tap(k));
        $('plPad').appendChild(b);
    });
    $('plGo').addEventListener('click', () => (step === 1 ? next() : login()));
    $('plBack').addEventListener('click', () => { step = 1; pin = ''; bad = false; showErr(''); draw(); });
    document.addEventListener('keydown', (e) => {
        if (/^\d$/.test(e.key)) tap(e.key);
        else if (e.key === 'Backspace') tap('del');
        else if (e.key === 'Enter') (step === 1 ? next() : login());
    });
    draw();
})();
</script>
</body>
</html>
