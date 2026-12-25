from pathlib import Path

import pytest

from ltx_video_agent.media import MediaError, store_reference_files

PNG = b"\x89PNG\r\n\x1a\n" + b"test" * 10
MP4 = b"\x00\x00\x00\x18ftypmp42" + b"x" * 32


def test_rejects_path_traversal_duplicate_and_bad_media(tmp_path: Path) -> None:
    with pytest.raises(MediaError):
        store_reference_files(tmp_path, "job", [("../bad.png", "image/png", PNG)])
    with pytest.raises(MediaError):
        store_reference_files(tmp_path, "job", [("a.png", "image/png", PNG), ("a.png", "image/png", PNG)])
    with pytest.raises(MediaError):
        store_reference_files(tmp_path, "job", [("fake.png", "image/png", b"not-a-png")])
    with pytest.raises(MediaError):
        store_reference_files(tmp_path, "job", [("video.mp4", "video/mp4", b"not-video")])


def test_stores_bounded_accepted_images_below_root(tmp_path: Path) -> None:
    assets = store_reference_files(tmp_path, "job", [("reference.png", "image/png", PNG)], max_file_bytes=1024)
    assert len(assets) == 1
    assert assets[0].path.is_relative_to(tmp_path)
    assert assets[0].path.read_bytes() == PNG


def test_rejects_oversized_reference(tmp_path: Path) -> None:
    with pytest.raises(MediaError):
        store_reference_files(tmp_path, "job", [("reference.png", "image/png", PNG)], max_file_bytes=4)
