# -*- coding: utf-8 -*-

import json
import os

from calibre.ebooks.metadata.book.json_codec import JsonCodec

DEST_FILENAME = 'smartcollections.metadata.calibre'


def device_prefixes(device):
    prefixes = []
    for attr in ('_main_prefix', '_card_a_prefix', '_card_b_prefix'):
        prefix = getattr(device, attr, None)
        if prefix:
            normalized = os.path.normpath(prefix)
            if normalized not in prefixes:
                prefixes.append(normalized)
    return prefixes


def find_koreader_dir(device, rel_path):
    rel = rel_path.strip('/\\').replace('\\', '/')
    for prefix in device_prefixes(device):
        candidate = os.path.join(prefix, *rel.split('/'))
        if os.path.isdir(candidate):
            return candidate

    main = getattr(device, '_main_prefix', None)
    if main:
        return os.path.join(main, *rel.split('/'))
    return None


def is_supported_device(device):
    if device is None:
        return False
    try:
        from calibre.devices.usbms.driver import USBMS

        return isinstance(device, USBMS)
    except Exception:
        return hasattr(device, '_main_prefix')


def _book_db_id(book):
    for attr in ('db_id', 'application_id', 'calibre_id'):
        value = getattr(book, attr, None)
        if value:
            return value
    return None


def _iter_device_books(device):
    seen = set()
    for main_memory in (True, False):
        try:
            books = device.books(main_memory=main_memory)
        except TypeError:
            books = device.books()
        except Exception:
            continue
        for book in books or []:
            key = getattr(book, 'lpath', None) or getattr(book, 'path', None)
            if not key or key in seen:
                continue
            seen.add(key)
            yield book


def build_entries(db, device):
    codec = JsonCodec(field_metadata=db.field_metadata)
    entries = []

    for book in _iter_device_books(device):
        book_id = _book_db_id(book)
        if not book_id:
            continue
        try:
            mi = db.get_metadata(book_id, get_user_categories=True)
        except Exception:
            continue

        if not getattr(book, 'lpath', None):
            continue

        if hasattr(book, 'set_all_user_metadata'):
            book.set_all_user_metadata(mi.get_all_user_metadata(make_copy=True))
        else:
            for field in ('title', 'authors', 'tags', 'series', 'series_index', 'comments'):
                if hasattr(mi, field):
                    setattr(book, field, getattr(mi, field))

        entries.append(codec.encode_book_metadata(book))

    return entries


def deploy(db, device, prefs):
    if not is_supported_device(device):
        raise RuntimeError('No supported USB device is connected.')

    rel_path = prefs.get('koreader_rel_path') or '.adds/koreader'
    ko_dir = find_koreader_dir(device, rel_path)
    if not ko_dir:
        raise RuntimeError(
            'Could not find KOReader on the device. '
            f'Looked for {rel_path!r} on the device mount.'
        )

    entries = build_entries(db, device)
    if not entries:
        raise RuntimeError(
            'No books on the device could be matched to the open Calibre library.'
        )

    cache_dir = os.path.join(ko_dir, 'cache')
    os.makedirs(cache_dir, exist_ok=True)
    dest = os.path.join(cache_dir, DEST_FILENAME)
    tmp = dest + '.tmp'

    payload = json.dumps(entries, indent=2)
    if not isinstance(payload, bytes):
        payload = payload.encode('utf-8')

    with open(tmp, 'wb') as handle:
        handle.write(payload)
        handle.flush()
        os.fsync(handle.fileno())
    os.replace(tmp, dest)

    columns = set()
    for entry in entries:
        user_metadata = entry.get('user_metadata') or {}
        for key, meta in user_metadata.items():
            if isinstance(meta, dict):
                label = meta.get('label') or meta.get('name') or key
                columns.add(str(label).lstrip('#'))

    return {
        'dest': dest,
        'book_count': len(entries),
        'columns': sorted(columns),
        'koreader_dir': ko_dir,
    }
