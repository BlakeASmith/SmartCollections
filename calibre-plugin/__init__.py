# -*- coding: utf-8 -*-

from calibre.customize import InterfaceActionBase

__version__ = (1, 0, 0)


class SmartCollectionsSyncBase(InterfaceActionBase):
    name = 'Smart Collections Metadata Sync'
    description = (
        'Automatically deploy Calibre metadata (including custom columns such as '
        'fanfic-organizer collections) to KOReader for the Smart Collections plugin.'
    )
    supported_platforms = ['windows', 'osx', 'linux']
    author = 'BlakeASmith'
    version = __version__
    minimum_calibre_version = (5, 0, 0)

    actual_plugin = (
        'calibre_plugins.smartcollections_sync.action:SmartCollectionsSyncAction'
    )

    def is_customizable(self):
        return True

    def config_widget(self):
        from calibre_plugins.smartcollections_sync.config import ConfigWidget

        return ConfigWidget()

    def save_settings(self, config_widget):
        config_widget.save_settings()
