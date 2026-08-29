# -*- coding: utf-8 -*-

import os

from calibre.utils.config import JSONConfig
from qt.core import QCheckBox, QFormLayout, QHBoxLayout, QLabel, QLineEdit, QWidget

PLUGIN_CONFIG = JSONConfig('plugins/Smart Collections Metadata Sync.json')

DEFAULTS = {
    'auto_deploy_on_connect': True,
    'koreader_rel_path': '.adds/koreader',
    'show_success_dialog': False,
}


def load_prefs():
    prefs = dict(DEFAULTS)
    for key, value in DEFAULTS.items():
        prefs[key] = PLUGIN_CONFIG.get(key, value)
    return prefs


def save_prefs(prefs):
    for key, value in DEFAULTS.items():
        PLUGIN_CONFIG[key] = prefs.get(key, value)
    PLUGIN_CONFIG.commit()


class ConfigWidget(QWidget):
    def __init__(self, parent=None):
        QWidget.__init__(self, parent)
        self.prefs = load_prefs()

        layout = QFormLayout(self)

        self.auto_deploy = QCheckBox(
            'Deploy metadata automatically when a device is connected'
        )
        self.auto_deploy.setChecked(self.prefs['auto_deploy_on_connect'])
        layout.addRow(self.auto_deploy)

        self.show_success = QCheckBox(
            'Show a confirmation dialog after each automatic deploy'
        )
        self.show_success.setChecked(self.prefs['show_success_dialog'])
        layout.addRow(self.show_success)

        self.koreader_path = QLineEdit(self.prefs['koreader_rel_path'])
        self.koreader_path.setPlaceholderText('.adds/koreader')
        layout.addRow('KOReader folder on device:', self.koreader_path)

        help_text = QLabel(
            'Writes smartcollections.metadata.calibre to '
            '<koreader>/cache/ on the connected device. '
            'Default KOReader location on Kobo is .adds/koreader.'
        )
        help_text.setWordWrap(True)
        layout.addRow(help_text)

    def save_settings(self):
        self.prefs['auto_deploy_on_connect'] = self.auto_deploy.isChecked()
        self.prefs['show_success_dialog'] = self.show_success.isChecked()
        self.prefs['koreader_rel_path'] = (
            self.koreader_path.text().strip() or DEFAULTS['koreader_rel_path']
        )
        save_prefs(self.prefs)
