(() => {
    'use strict';

    const WRAPPER_ID = 'topa-le-array-spin-wrapper';

    function fixArrayOpsSpacing() {
        const form = document.forms.arrayOps;

        if (!form) {
            return;
        }

        Array.from(form.children).forEach((element) => {
            if (
                element.tagName === 'P' &&
                !element.textContent.trim()
            ) {
                element.style.setProperty('margin', '0', 'important');
                element.style.setProperty('display', 'none', 'important');
            }
        });
    }

    function applyArraySpinWrapper() {
        fixArrayOpsSpacing();

        const button = document.getElementById('spinup-button');

        if (!button) {
            return;
        }

        const table = button.closest(
            'table.ArrayOperation-Table.array_status.noshift'
        );

        if (!table) {
            return;
        }

        if (table.parentElement && table.parentElement.id === WRAPPER_ID) {
            return;
        }

        const wrapper = document.createElement('div');
        wrapper.id = WRAPPER_ID;

        table.parentNode.insertBefore(wrapper, table);
        wrapper.appendChild(table);
    }

    if (document.readyState === 'loading') {
        document.addEventListener(
            'DOMContentLoaded',
            applyArraySpinWrapper,
            { once: true }
        );
    } else {
        applyArraySpinWrapper();
    }

    const observer = new MutationObserver(applyArraySpinWrapper);

    observer.observe(document.documentElement, {
        childList: true,
        subtree: true
    });
})();


/* topa-LE Community Apps category label
 * Hide the category pill when Community Apps supplies only &nbsp;.
 * Show it again when a real category name is present.
 */
(() => {
    const syncCommunityAppsCategory = () => {
        const el = document.querySelector(
            '.searchArea .category.categoryLine'
        );

        if (!el) {
            return;
        }

        const hasText = el.textContent.trim().length > 0;

        el.style.setProperty(
            'display',
            hasText ? 'inline-flex' : 'none',
            'important'
        );
    };

    const initCommunityAppsCategory = () => {
        if (window.topaCommunityAppsCategoryObserver) {
            window.topaCommunityAppsCategoryObserver.disconnect();
        }

        syncCommunityAppsCategory();

        const searchArea = document.querySelector('.searchArea');

        if (!searchArea) {
            return;
        }

        window.topaCommunityAppsCategoryObserver =
            new MutationObserver(syncCommunityAppsCategory);

        window.topaCommunityAppsCategoryObserver.observe(searchArea, {
            childList: true,
            characterData: true,
            subtree: true
        });
    };

    if (document.readyState === 'loading') {
        document.addEventListener(
            'DOMContentLoaded',
            initCommunityAppsCategory,
            { once: true }
        );
    } else {
        initCommunityAppsCategory();
    }
})();

/* topa-LE WebTerminal Popup Size - START */
document.addEventListener('DOMContentLoaded', function () {
    if (typeof window.openTerminal !== 'function') {
        return;
    }

    window.openTerminal = function(tag, name, more) {
        if (/MSIE|Edge/.test(navigator.userAgent)) {
            swal({
                title: "_(Unsupported Feature)_",
                text: "_(Sorry, this feature is not supported by MSIE/Edge)_.<br>_(Please try a different browser)_",
                type: 'error',
                html: true,
                animation: 'none',
                confirmButtonText: "_(Ok)_"
            });
            return;
        }

        name = name.replace(/[ #]/g, "_");

        tty_window = makeWindow(
            name + (more == '.log' ? more : ''),
            screen.availHeight,
            screen.availWidth
        );

        if (tty_window === null) {
            throw new Error('Failed to open terminal window');
        }

        var socket = ['ttyd', 'syslog'].includes(tag)
            ? '/webterminal/' + tag + '/'
            : '/logterminal/' + name + (more == '.log' ? more : '') + '/';

        $.get(
            '/webGui/include/OpenTerminal.php',
            {tag: tag, name: name, more: more},
            function() {
                setTimeout(function() {
                    tty_window.location = socket;
                    tty_window.focus();
                }, 200);
            }
        );
    };
});
/* topa-LE WebTerminal Popup Size - END */

/* topa-LE Share Settings Array Stop Notice - START */
document.addEventListener('DOMContentLoaded', function () {
    const notice = [...document.querySelectorAll('em')].find(el =>
        el.textContent.trim() === 'Zum Ändern muss das Array gestoppt sein'
    );

    if (notice) {
        notice.classList.add('notice', 'topa-array-stop-notice');
    }
});
/* topa-LE Share Settings Array Stop Notice - END */

/* topa-LE GUI Search Placeholder - START */
document.addEventListener('DOMContentLoaded', function () {
    const setupSearchBox = () => {
        const search = document.querySelector('#guiSearchBox');

        if (!search || search.dataset.topaSearchReady === '1') {
            return;
        }

        search.dataset.topaSearchReady = '1';

        let locale = document.documentElement.lang || '';

        if (!locale) {
            try {
                if (window.jQuery && jQuery.cookie) {
                    locale = jQuery.cookie('locale') || '';
                }
            } catch (error) {
                // Keep the German default if no locale is available.
            }
        }

        const placeholder = /^en(?:[_-]|$)/i.test(locale)
            ? 'Enter search term ...'
            : 'Suchbegriff hier eingeben ...';

        search.setAttribute('placeholder', placeholder);

        search.addEventListener('pointerdown', function () {
            search.classList.add('topa-search-user-active');
        });

        search.addEventListener('blur', function () {
            if (!search.value) {
                search.classList.remove('topa-search-user-active');
            }
        });
    };

    setupSearchBox();

    const observer = new MutationObserver(function () {
        setupSearchBox();
    });

    observer.observe(document.body, {
        childList: true,
        subtree: true
    });
});
/* topa-LE GUI Search Placeholder - END */

/* topa-LE OS Downgrade Release Notes - START */
(function () {
    function setupDowngradeReleaseNotes() {
        const root = document.querySelector('unraid-downgrade-os');

        if (!root) {
            return;
        }

        const releaseNote = [...root.querySelectorAll('span[role="button"]')]
            .find(el => el.textContent.trim().endsWith('Versionshinweise'));

        if (releaseNote) {
            releaseNote.classList.add('topa-downgrade-release-notes');
        }
    }

    function initDowngradeReleaseNotes() {
        setupDowngradeReleaseNotes();

        const observer = new MutationObserver(setupDowngradeReleaseNotes);

        observer.observe(document.body, {
            childList: true,
            subtree: true
        });
    }

    if (document.readyState === 'loading') {
        document.addEventListener(
            'DOMContentLoaded',
            initDowngradeReleaseNotes,
            { once: true }
        );
    } else {
        initDowngradeReleaseNotes();
    }
})();
/* topa-LE OS Downgrade Release Notes - END */

/* ==========================================================
   Header branding - storage icon
   ========================================================== */

(function topaHeaderStorageIcon() {
    /*
     * Support the legacy Vue header and the Unraid 7.4 header.
     * Keep the original storage icon for both implementations.
     */
    const selector = [
        'unraid-header-os-version[data-vue-mounted="true"] a[href="https://unraid.net"]',
        '#UnraidHeader .uh-logo-block a[href="https://unraid.net"]'
    ].join(', ');

    function installStorageIcon() {
        const links = document.querySelectorAll(selector);

        for (const link of links) {
            if (link.querySelector('.topa-storage-icon')) {
                continue;
            }

            const logo = link.querySelector(
                ':scope > img, :scope > svg:not(.topa-storage-icon)'
            );

            if (!logo) {
                continue;
            }

            const icon = document.createElementNS(
                'http://www.w3.org/2000/svg',
                'svg'
            );

            icon.setAttribute('class', 'topa-storage-icon');
            icon.setAttribute('viewBox', '0 0 48 48');
            icon.setAttribute('aria-hidden', 'true');
            icon.setAttribute('focusable', 'false');

            icon.innerHTML = `
                <defs>
                    <linearGradient
                        id="topa-header-storage-gradient"
                        x1="5"
                        y1="43"
                        x2="43"
                        y2="5"
                        gradientUnits="userSpaceOnUse">
                        <stop offset="0" stop-color="#e32929"></stop>
                        <stop offset="1" stop-color="#ff8d30"></stop>
                    </linearGradient>
                </defs>

                <g
                    fill="none"
                    stroke="url(#topa-header-storage-gradient)"
                    stroke-width="2.4"
                    stroke-linecap="round"
                    stroke-linejoin="round">
                    <ellipse cx="24" cy="10" rx="16" ry="6"></ellipse>

                    <path d="
                        M8 10v10
                        c0 3.3 7.2 6 16 6
                        s16-2.7 16-6V10
                    "></path>

                    <path d="
                        M8 20v10
                        c0 3.3 7.2 6 16 6
                        s16-2.7 16-6V20
                    "></path>

                    <path d="
                        M8 30v8
                        c0 3.3 7.2 6 16 6
                        s16-2.7 16-6v-8
                    "></path>
                </g>
            `;

            link.insertBefore(icon, logo);
        }
    }

    installStorageIcon();

    /*
     * Vue may replace the header during navigation or rendering.
     * Observe newly added elements and restore the icon when needed.
     */
    const observer = new MutationObserver((mutations) => {
        const headerChanged = mutations.some((mutation) => {
            if (mutation.target.closest?.(
                'unraid-header-os-version, #UnraidHeader'
            )) {
                return true;
            }

            return Array.from(mutation.addedNodes).some((node) => {
                if (node.nodeType !== Node.ELEMENT_NODE) {
                    return false;
                }

                return node.matches?.(
                    'unraid-header-os-version, #UnraidHeader'
                ) || node.querySelector?.(
                    'unraid-header-os-version, #UnraidHeader'
                );
            });
        });

        if (headerChanged) {
            installStorageIcon();
        }
    });

    observer.observe(document.documentElement, {
        childList: true,
        subtree: true
    });
})();

/* topa-LE OS Update Button Hover - START */
document.addEventListener('DOMContentLoaded', function () {
    const setupUpdateOsHover = () => {
        const root = document.querySelector('unraid-update-os.unapi');

        if (!root || root.dataset.topaUpdateHoverReady === '1') {
            return;
        }

        root.dataset.topaUpdateHoverReady = '1';

        const actionButtons = root.querySelectorAll(
            '.inline-flex.shrink-0.grow.flex-col.items-center.gap-4 > span[role="button"]'
        );

        actionButtons.forEach((button, index) => {
            button.addEventListener('pointerenter', function () {
                if (index === 0) {
                    button.style.setProperty(
                        'background',
                        'linear-gradient(90deg, #f16a45 0%, #f49a70 55%, #f6c7a4 100%)',
                        'important'
                    );
                } else {
                    button.style.setProperty('background', '#c1d5e9', 'important');
                    button.style.setProperty('background-color', '#c1d5e9', 'important');
                }
            });

            button.addEventListener('pointerleave', function () {
                if (index === 0) {
                    button.style.setProperty(
                        'background',
                        'linear-gradient(90deg, #ef5b32 0%, #f28a5c 55%, #f3bb8e 100%)',
                        'important'
                    );
                } else {
                    button.style.setProperty('background', '#aebfc8', 'important');
                    button.style.setProperty('background-color', '#aebfc8', 'important');
                }
            });
        });

        const versionButton = root.querySelector(
            '.inline-flex.flex-wrap.items-center.justify-start.gap-2 > span[role="button"]'
        );

        const versionBadge = versionButton?.querySelector('span.bg-gray-200');

        if (versionButton && versionBadge) {
            versionButton.addEventListener('pointerenter', function () {
                versionBadge.style.setProperty('background', '#405f4d', 'important');
                versionBadge.style.setProperty('background-color', '#405f4d', 'important');
            });

            versionButton.addEventListener('pointerleave', function () {
                versionBadge.style.setProperty('background', '#30483b', 'important');
                versionBadge.style.setProperty('background-color', '#30483b', 'important');
            });
        }
    };

    setupUpdateOsHover();

    const observer = new MutationObserver(setupUpdateOsHover);

    observer.observe(document.body, {
        childList: true,
        subtree: true
    });
});
/* topa-LE OS Update Button Hover - END */

/* topa-LE New Configuration Page - START */
document.addEventListener('DOMContentLoaded', function () {
    const form = document.querySelector('#displaybox .content form[name="newConfig"]');

    if (!form || form.dataset.topaNewConfigReady === '1') {
        return;
    }

    form.dataset.topaNewConfigReady = '1';

    const content = form.closest('.content');

    if (!content) {
        return;
    }


    /*
     * Oberen Erklärungstext in den bestätigten Info-Container setzen.
     */
    const infoParagraphs = [...content.querySelectorAll(':scope > p')].filter(p => {
        const text = p.textContent.trim();

        return (
            text.startsWith('Mit diesem Dienstprogramm') ||
            text.startsWith('Das ist nützlich') ||
            text.includes('"Aktuelle Zuweisungen beibehalten"')
        );
    });

    if (infoParagraphs.length === 3) {
        const info = document.createElement('div');
        info.className = 'topa-newconfig-info';

        infoParagraphs[0].parentNode.insertBefore(
            info,
            infoParagraphs[0]
        );

        infoParagraphs.forEach(p => {
            info.appendChild(p);
        });
    }


    /*
     * Kritische Warnung:
     * <strong> bleibt der rote Warnblock.
     * Der nachfolgende Erklärungstext wird in einen eigenen Container
     * unterhalb der Warnung verschoben.
     */
    const danger = [...content.querySelectorAll('strong')].find(el =>
        el.textContent.trim().startsWith(
            'BENUTZE DIESES DIENSTPROGRAMM NICHT'
        )
    );

    if (danger) {
        const dangerParagraph = danger.parentElement;

        if (dangerParagraph && dangerParagraph.tagName === 'P') {
            danger.classList.add('topa-newconfig-danger');
            dangerParagraph.classList.add('topa-newconfig-danger-row');

            const restNodes = [];
            let node = danger.nextSibling;

            while (node) {
                const next = node.nextSibling;
                restNodes.push(node);
                node = next;
            }

            if (restNodes.length) {
                const explanation = document.createElement('div');
                explanation.className =
                    'topa-newconfig-danger-explanation';

                restNodes.forEach(restNode => {
                    explanation.appendChild(restNode);
                });

                dangerParagraph.insertAdjacentElement(
                    'afterend',
                    explanation
                );
            }
        }
    }


    /*
     * Zeile "Aktuelle Zuweisungen beibehalten" auf die gemeinsame
     * 1180-px-Flucht setzen.
     */
    const assignmentLabel = [...form.querySelectorAll('*')]
        .filter(el => el.children.length === 0)
        .find(el =>
            el.textContent.trim() ===
            'Aktuelle Zuweisungen beibehalten:'
        );

    if (assignmentLabel) {
        let assignmentRow = assignmentLabel.parentElement;

        while (
            assignmentRow &&
            assignmentRow !== form &&
            !assignmentRow.querySelector('select')
        ) {
            assignmentRow = assignmentRow.parentElement;
        }

        if (assignmentRow && assignmentRow !== form) {
            assignmentRow.classList.add(
                'topa-newconfig-assignments'
            );
        }
    }


    /*
     * Vorhandenen Stop-Hinweis der New-Configuration-Seite durch
     * dieselbe bereits bestätigte Warnbox ersetzen, die auch bei den
     * Share Settings verwendet wird.
     */
    const stopText = 'Zum Ändern muss das Array gestoppt sein';

    const stopSpan = [...form.querySelectorAll('span')].find(el =>
        el.textContent.trim() === stopText
    );

    if (stopSpan) {
        const originalRow = stopSpan.parentElement;

        const stopRow = document.createElement('div');
        stopRow.className = 'topa-newconfig-array-stop-row';

        const notice = document.createElement('em');
        notice.className = 'notice topa-array-stop-notice';
        notice.textContent = stopText;

        stopRow.appendChild(notice);

        stopSpan.style.display = 'none';

        if (originalRow) {
            originalRow.insertAdjacentElement(
                'afterend',
                stopRow
            );
        }
    }


    /*
     * Gemeinsamen Bereich von ANWENDEN und FERTIG auf dieselbe Flucht
     * setzen. Button-Design selbst bleibt unverändert.
     */
    const buttons = [...form.querySelectorAll(
        'input[type="submit"], input[type="button"], button'
    )];

    const applyButton = buttons.find(el =>
        (el.value || el.textContent || '')
            .trim()
            .toUpperCase() === 'ANWENDEN'
    );

    const doneButton = buttons.find(el =>
        (el.value || el.textContent || '')
            .trim()
            .toUpperCase() === 'FERTIG'
    );

    if (applyButton && doneButton) {
        let buttonRow = applyButton.parentElement;

        while (
            buttonRow &&
            buttonRow !== form &&
            !buttonRow.contains(doneButton)
        ) {
            buttonRow = buttonRow.parentElement;
        }

        if (buttonRow && buttonRow !== form) {
            buttonRow.classList.add(
                'topa-newconfig-buttons'
            );
        }
    }
});
/* topa-LE New Configuration Page - END */

/* topa-LE VM Template Selection Container - START */
(() => {
    'use strict';

    function applyVMTemplateContainer() {
        const content = document.querySelector('#displaybox > .content');

        if (!content) return;

        const templates = [...content.querySelectorAll('.vmtemplate')];

        if (!templates.length) return;

        const parent = templates[0].parentElement;

        if (!parent || parent.classList.contains('topa-vm-selection')) {
            return;
        }

        const sections = [...parent.children].filter(element =>
            element.classList.contains('vmheader') ||
            element.classList.contains('vmtemplate')
        );

        if (!sections.length) return;

        const wrapper = document.createElement('div');
        wrapper.className = 'topa-vm-selection';

        parent.insertBefore(wrapper, sections[0]);
        sections.forEach(element => wrapper.appendChild(element));
    }

    if (document.readyState === 'loading') {
        document.addEventListener(
            'DOMContentLoaded',
            applyVMTemplateContainer,
            { once: true }
        );
    } else {
        applyVMTemplateContainer();
    }
})();
/* topa-LE VM Template Selection Container - END */
