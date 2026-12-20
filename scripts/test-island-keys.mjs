// Run after npm ci with node scripts/test-island-keys.mjs
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import ts from 'typescript';

const source = readFileSync(new URL('../src/utils/islandKeys.ts', import.meta.url), 'utf8');
const { outputText } = ts.transpileModule(source, {
    compilerOptions: { target: ts.ScriptTarget.ES2020, module: ts.ModuleKind.ESNext },
});
const { islandTabIndex, islandFind, islandEscape } = await import(
    'data:text/javascript;base64,' + Buffer.from(outputText).toString('base64')
);

const command = key => ({ key, metaKey: true });
const escape = { key: 'Escape', metaKey: false };

test('Command digits address the visible navigation order, starting at zero', () => {
    for (let i = 1; i <= 9; i++) {
        assert.equal(islandTabIndex(command(String(i))), i - 1);
        assert.equal(islandTabIndex({ key: String(i), metaKey: false }), null);
    }
    for (const key of ['0', '10', 'ArrowLeft', 'Escape', 'f']) {
        assert.equal(islandTabIndex(command(key)), null);
    }
});

test('only Command-F opens search and only unmodified Escape dismisses', () => {
    assert.equal(islandFind(command('f')), true);
    assert.equal(islandFind(command('F')), true);
    assert.equal(islandFind({ key: 'f', metaKey: false }), false);
    assert.equal(islandEscape(escape), true);
    assert.equal(islandEscape(command('Escape')), false);
    assert.equal(islandEscape({ key: 'Enter', metaKey: false }), false);
});

test('IME, repeats, handled events and other shortcut chords keep their own events', () => {
    for (const blocked of [
        { isComposing: true }, { keyCode: 229 }, { repeat: true }, { defaultPrevented: true },
        { ctrlKey: true }, { altKey: true }, { shiftKey: true },
    ]) {
        assert.equal(islandTabIndex({ ...command('1'), ...blocked }), null);
        assert.equal(islandFind({ ...command('f'), ...blocked }), false);
        assert.equal(islandEscape({ ...escape, ...blocked }), false);
    }
});
