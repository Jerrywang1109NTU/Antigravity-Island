import { useEffect, useState } from 'react';
import { invoke } from '@tauri-apps/api/core';
import { useTranslation } from 'react-i18next';
import { showToast } from '../common/ToastContainer';

export default function IslandSetting() {
    const { t } = useTranslation();
    const [enabled, setEnabled] = useState<boolean | null>(null);
    const [pending, setPending] = useState(false);

    useEffect(() => {
        let active = true;
        invoke<boolean>('island_preference').then(value => {
            if (active) setEnabled(value);
        }).catch(() => {
            if (active) showToast(t('settings.general.island_error'), 'error');
        });
        return () => { active = false; };
    }, [t]);

    const toggle = async () => {
        setPending(true);
        try {
            setEnabled(await invoke<boolean>('island_preference', { enabled: !enabled }));
        } catch {
            showToast(t('settings.general.island_error'), 'error');
        } finally {
            setPending(false);
        }
    };

    return (
        <label className="flex cursor-pointer items-center justify-between gap-4 rounded-lg border border-gray-100 bg-gray-50 p-4 dark:border-base-300 dark:bg-base-200">
            <span>
                <span className="block font-medium text-gray-900 dark:text-base-content">{t('settings.general.island')}</span>
                <span className="mt-1 block text-sm text-gray-600 dark:text-gray-400">{t('settings.general.island_desc')}</span>
            </span>
            <input type="checkbox" className="peer sr-only" checked={!!enabled} disabled={pending || enabled === null}
                aria-label={t('settings.general.island')} onChange={toggle} />
            <span aria-hidden className="relative h-6 w-11 shrink-0 rounded-full bg-gray-200 after:absolute after:left-0.5 after:top-0.5 after:h-5 after:w-5 after:rounded-full after:bg-white after:transition-transform peer-checked:bg-blue-500 peer-checked:after:translate-x-full peer-focus-visible:ring-2 peer-focus-visible:ring-blue-500 peer-disabled:opacity-50 dark:bg-base-300" />
        </label>
    );
}
