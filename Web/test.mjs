// What the shared browser test (BBCGameKit/Web/test.mjs) needs to know about this game.
export default {
  // How far the monkey must go along the rail. The mouse only presses the buttons.
  stepRight: 40, stickRight: 40, mouse: false, stickAlone: true,
  hiRes: ['CrazyPainter.hiResMode', 'b:1'],  // the setting that keeps the Hi-Res picture
  steady: 'webGame.game.test_set(2, 0)',     // a new game, when he can move
  keysSteady: true,
  saves: 'CrazyPainter',
  goodScore: 'webGame.game.test_set(0, 0)',  // its score is good enough, and he stands still until he is caught
  async play({ js, key, tap, state, check, sleep, shoot }) {
    const is = n => js('webGame.game.test_state(' + n + ')');
    await key('Digit8', '*', true);          // held before he starts, at a corner, as he walks on by himself
    await js('webGame.game.test_set(0, 0)');
    const y0 = await is(8);
    await sleep(500); await key('Digit8', '*', false);
    check('* climbs, as on the BBC', (await is(8)) > y0 + 20, y0 + ' to ' + (await is(8)));
    await js(this.steady); await sleep(100);
    const jumps = await is(12);
    await tap('Space', ' '); await sleep(100);
    check('Space jumps', (await is(12)) === jumps - 1);
    const s0 = (await state()).score;
    for (const k of ['ArrowRight', 'ArrowUp', 'ArrowLeft']) { await key(k, k, true); await sleep(700); await key(k, k, false); }
    check('painting scores points', (await state()).score > s0, s0 + ' to ' + (await state()).score);
    await js('webGame.game.test_set(1, 0)'); await sleep(200);
    await js('window.testHold = true'); await shoot('bonus'); await js('window.testHold = false');
    check('the bonus stage', (await is(10)) === 1);
    await tap('Space', ' ');
    await js('for (let i = 0; i < 1800 && webGame.game.test_state(10); i++) webGame.step(1/60)');
    check('leads to the next stage', !(await is(10)), JSON.stringify(await state()));
    // The controller, from the title page to a name in the high scores, though F8 says KEYS.
    await tap('F11', 'F11');
    await js(`window.pad = { index: 0, connected: true, mapping: 'standard', id: 'Test', axes: [0,0,0,0], buttons: Array.from({ length: 17 }, () => ({ value: 0 })) };
      pad.vibrationActuator = { playEffect: async (kind, e) => { felt.push(Math.round(e.duration)); } }; window.felt = [];
      navigator.getGamepads = () => [window.pad]`);
    const hold = async (b, ms = 120) => { await js('pad.buttons[' + b + '].value = 1'); await sleep(ms); await js('pad.buttons[' + b + '].value = 0'); await sleep(120); };
    await sleep(100); await hold(0, 2600);
    check('A starts a game, and does not jump as well', (await state()).phase === 1 && (await is(12)) === 3, JSON.stringify(await state()) + ' jumps ' + (await is(12)));
    await js(this.steady); await sleep(100); await hold(1);
    check('its other buttons jump', (await is(12)) === 2);
    await tap('F11', 'F11'); await hold(9);
    check('Options starts a game, and does not pause it as well', (await state()).phase === 1 && (await state()).paused === 0);
    await js(this.goodScore);
    await js('window.testHold = true; for (let i = 0; i < 40000 && webGame.game.test_state(4) !== 2; i++) webGame.step(1/60); window.testHold = false');
    const f = await js('felt'); check('losing a life is felt', f.includes(640), f.join());
    await hold(12); await hold(0); await hold(13); await hold(0); await hold(1); await hold(0); await hold(0);
    const names = await js("localStorage.getItem(document.body.dataset.game + './saves/CrazyPainter/highscores.json')");
    check('and enters a name', (await state()).phase === 0 && /"B A"/.test(names), names);
    await tap('F8', 'F8');
    await js('felt.length = 0; ' + this.goodScore + '; window.testHold = true; for (let i = 0; i < 1800; i++) webGame.step(1/60); window.testHold = false');
    check('but not with KEYS', (await js('felt.length')) === 0 && (await state()).lives < 3, JSON.stringify(await state()));
    await js('navigator.getGamepads = () => []'); await sleep(100);
    await js(this.steady);
  },
  // Every frame of the forty minutes: wandering, every stage, the bonus ladder and the pages.
  keepGoing: `if (i % 40 === 13) { const k = [126, 125, 123, 124][Math.floor(i / 40) * 7 % 11 % 4]; for (const c of [126, 125]) g.game_key(c, 0, 0); g.game_key(k, 1, 0); }
    if (i % 5000 === 2500) g.test_set(0, Math.floor(i / 5000) % 12);
    if (i % 9000 === 7000) g.test_set(1, 0);
    if (i % 7000 === 3500) { press(97); press(98); press(96); press(96); press(122); }
    if (i % 30000 === 29000) press(103);`,
};
