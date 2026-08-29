# -*- coding: utf-8 -*-

from functools import partial

from calibre.gui2.actions import InterfaceActionWithShortcut
from calibre.gui2.device import device_signals
from calibre.gui2.dialogs.message_box import error_dialog, info_dialog
from qt.core import QTimer

from calibre_plugins.smartcollections_sync.config import load_prefs
from calibre_plugins.smartcollections_sync.deploy import deploy, is_supported_device


class SmartCollectionsSyncAction(InterfaceActionWithShortcut):
    name = 'Smart Collections Metadata Sync'
    action_spec = (
        'Smart Collections metadata',
        None,
        'Deploy Calibre metadata (including custom columns) to KOReader '
        'for the Smart Collections plugin',
        None,
    )

    def genesis(self):
        self.qaction.triggered.connect(self.manual_deploy)
        device_signals.device_metadata_available.connect(
            self._on_device_metadata_available
        )

    def _connected_device(self):
        try:
            return self.gui.device_manager.connected_device
        except Exception:
            return None

    def _on_device_metadata_available(self):
        prefs = load_prefs()
        if not prefs.get('auto_deploy_on_connect', True):
            return
        QTimer.singleShot(0, self._schedule_auto_deploy)

    def _schedule_auto_deploy(self):
        def wait_for_jobs():
            job_manager = self.gui.job_manager
            if job_manager.has_device_jobs(queued_also=True):
                QTimer.singleShot(500, wait_for_jobs)
                return
            self.deploy(silent=not load_prefs().get('show_success_dialog', False))

        wait_for_jobs()

    def manual_deploy(self):
        self.deploy(silent=False)

    def deploy(self, silent=False):
        device = self._connected_device()
        if not is_supported_device(device):
            if not silent:
                error_dialog(
                    self.gui,
                    'Smart Collections metadata',
                    'Connect a Kobo (or other USB device) and open it in Calibre first.',
                    show=True,
                )
            return None

        prefs = load_prefs()
        try:
            result = deploy(self.gui.current_db, device, prefs)
        except Exception as exc:
            if not silent:
                error_dialog(
                    self.gui,
                    'Smart Collections metadata',
                    str(exc),
                    show=True,
                )
            return None

        if not silent:
            columns = result.get('columns') or []
            column_text = ', '.join(columns[:8])
            if len(columns) > 8:
                column_text += ', …'
            info_dialog(
                self.gui,
                'Smart Collections metadata',
                (
                    f'Deployed metadata for {result["book_count"]} book(s) to:\n'
                    f'{result["dest"]}\n\n'
                    f'Custom columns included: {column_text or "(none)"}\n\n'
                    'On the Kobo, open KOReader and use Tools → Smart Collections → '
                    'show custom columns to verify.'
                ),
                show=True,
            )
        return result
