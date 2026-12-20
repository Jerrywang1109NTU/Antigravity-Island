// Local to the embedded WebViews. Never register system-wide shortcuts.
function islandKey(event: KeyboardEvent, command: boolean): boolean {
    return !event.defaultPrevented && !event.repeat && !event.isComposing && event.keyCode !== 229
        && !event.altKey && !event.ctrlKey && !event.shiftKey && event.metaKey === command;
}

export function islandTabIndex(event: KeyboardEvent): number | null {
    return islandKey(event, true) && /^[1-9]$/.test(event.key) ? Number(event.key) - 1 : null;
}

export function islandFind(event: KeyboardEvent): boolean {
    return islandKey(event, true) && event.key.toLowerCase() === 'f';
}

export function islandEscape(event: KeyboardEvent): boolean {
    return islandKey(event, false) && event.key === 'Escape';
}

export function islandEditing(event: KeyboardEvent): boolean {
    const field = 'input, textarea, select, [role="textbox"], [role="combobox"], [contenteditable]:not([contenteditable="false"])';
    return !!(document.activeElement?.closest(field) || (event.target instanceof Element && event.target.closest(field)));
}

export function islandLayerOpen(): boolean {
    // Native dialogs, DaisyUI modals, portal backdrops, account/navigation menus,
    // and the GroupedSelect portal (which has no explicit ARIA role).
    const selector = 'dialog[open], .modal-open, .fixed.inset-0, [aria-modal="true"], [role="dialog"], '
        + '[role="alertdialog"], [role="menu"], [role="listbox"], .dropdown:focus-within .dropdown-content, '
        + 'body > .overflow-y-auto[style*="position: fixed"], .ant-dropdown, .ant-popover';
    return Array.from(document.querySelectorAll(selector)).some(layer =>
        layer.getClientRects().length > 0 && getComputedStyle(layer).visibility === 'visible'
    );
}
