const ICON = {
  shield: `<svg viewBox="0 0 24 24" fill="none"><path d="M12 2.5l7.5 2.8v5.6c0 4.8-3.2 9-7.5 10.6-4.3-1.6-7.5-5.8-7.5-10.6V5.3L12 2.5z" fill="#fff"/><path d="M8.6 12.2l2.3 2.3 4.6-4.8" stroke="#6B5CFF" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  android: `<svg viewBox="0 0 24 24" fill="#3DDC84"><path d="M3.5 18a8.5 8.5 0 0 1 17 0z"/><path d="M6.6 9.6 5 6.9M17.4 9.6 19 6.9" stroke="#3DDC84" stroke-width="1.6" stroke-linecap="round"/><circle cx="8.6" cy="14.4" r="1.1" fill="#070B1A"/><circle cx="15.4" cy="14.4" r="1.1" fill="#070B1A"/></svg>`,
  apple: `<svg viewBox="0 0 24 24" fill="#fff"><path d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701"/></svg>`,
};
function brand(el){
  el.innerHTML = `<div class="brand"><div class="logo">${ICON.shield}</div><span class="pkg">secure_screen_privacy</span></div>`;
}
function badges(el){
  el.innerHTML = `<div class="badges">
    <span class="badge">${ICON.apple} iOS</span>
    <span class="badge">${ICON.android} Android</span></div>`;
}
document.querySelectorAll('[data-brand]').forEach(brand);
document.querySelectorAll('[data-badges]').forEach(badges);
document.querySelectorAll('[data-icon]').forEach(e => e.innerHTML = ICON[e.dataset.icon]);
const APP = `<div class="app">
  <div class="app-top"><div class="av"></div><div><div class="hi">Good morning</div><div class="nm">Alex Morgan</div></div></div>
  <div class="card-bal"><div class="lbl">Total balance</div><div class="amt">$24,580.40</div>
    <div class="cardno">•••• 4821 &nbsp; 09/29</div></div>
  <div class="otp"><div class="lbl">One-time code</div><div class="code6">482 917</div></div>
  <div class="row"><div class="ic" style="background:#F59E0B"></div><div class="rt"><b>Coffee Lab</b><span>Today</span></div><div class="am">-$4.80</div></div>
  <div class="row"><div class="ic" style="background:#22C55E"></div><div class="rt"><b>Salary</b><span>Yesterday</span></div><div class="am pos">+$3,200</div></div>
  <div class="row"><div class="ic" style="background:#3B82F6"></div><div class="rt"><b>Transfer to Sam</b><span>Mon</span></div><div class="am">-$120.00</div></div>
  <div class="row"><div class="ic" style="background:#EC4899"></div><div class="rt"><b>Groceries</b><span>Sun</span></div><div class="am">-$56.20</div></div>
</div>`;
document.querySelectorAll('[data-app]').forEach(e => e.innerHTML = APP);
