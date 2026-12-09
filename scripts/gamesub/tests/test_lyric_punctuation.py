# Chinese subtitle test data in this file is written with \u escapes.
"""Sentence-final periods are a lyric presentation rule, not a database edit."""
import unittest
from gamesub.music import lyric_text, song_snapshot
from gamesub.live import Display
from gamesub.tracker import Timeline
from gamesub.fingerprint import Match

class LyricPunctuationTests(unittest.TestCase):
    def test_removes_chinese_english_and_fullwidth_periods(self):
        for src,expected in [('\u56de\u5bb6\u3002','\u56de\u5bb6'),('Go home.','Go home'),('\u53e5\u672b\uff0e','\u53e5\u672b'),('Go...','Go'),('\u7ed3\u675f\u3002\u3002','\u7ed3\u675f')]:
            with self.subTest(text=src):self.assertEqual(lyric_text(src),expected)
    def test_cleans_each_line_and_period_before_closing_quotes(self):
        self.assertEqual(lyric_text('\u7b2c\u4e00\u884c\u3002\r\nSecond line.  '),'\u7b2c\u4e00\u884c\nSecond line')
        self.assertEqual(lyric_text('\u4ed6\u8bf4“\u56de\u5bb6\u3002”'),'\u4ed6\u8bf4“\u56de\u5bb6”')
        self.assertEqual(lyric_text('She said "go home."'),'She said "go home"')
        self.assertEqual(lyric_text('(Go home.)'),'(Go home)')
    def test_keeps_internal_punctuation_and_other_end_marks(self):
        for text in ('Why?','\u522b\u8d70\uff01','Wait…','Mr. Jones','1.50','\u4ed6\u8bf4\uff1a\u8d70\u5427\uff0c\u670b\u53cb','It\'s fine'):
            self.assertEqual(lyric_text(text),text)
    def test_only_period_text_becomes_empty(self):
        self.assertEqual(lyric_text('\u3002 . '),'')
        self.assertEqual(lyric_text(None),'')
    def test_song_window_is_formatted_without_mutating_cues_or_metadata(self):
        cues=[(0,3,'Past.','\u8fc7\u53bb\u3002',''),(3,6,'Now.','\u73b0\u5728\u3002',''),(6,9,'Next.','\u63a5\u7740\u3002','')]
        line=Timeline('LOCKED','song',3.1,100,110,Match('song',3.1,100,.9,20,0,.1))
        metadata=dict(title='A Title.',artist='Artist.',instrumental=False)
        result=song_snapshot(metadata,cues,line,20,0,100)
        self.assertEqual([r['original'] for r in result['cues']],['Past','Now','Next'])
        self.assertEqual([r['translation'] for r in result['cues']],['\u8fc7\u53bb','\u73b0\u5728','\u63a5\u7740'])
        self.assertEqual(result['title'],'A Title.')
        self.assertEqual(result['current_index'],1)
        self.assertEqual(result['position_seconds'],3.1)
        self.assertEqual(cues[1][2:4],('Now.','\u73b0\u5728\u3002'))
    def test_normal_caption_fallback_formats_music_only(self):
        d=Display();d.duration=20;d.cues=[(0,9,'Lyric.','\u6b4c\u8bcd\u3002','')]
        d.line=Timeline('LOCKED','song',3.1,100,110,Match('song',3.1,100,.9,20,0,.1))
        d.source_kind='music'
        self.assertEqual((d.snapshot(100)['source_text'],d.snapshot(100)['translated_text']),('Lyric','\u6b4c\u8bcd'))
        d.source_kind='radio'
        self.assertEqual((d.snapshot(100)['source_text'],d.snapshot(100)['translated_text']),('Lyric.','\u6b4c\u8bcd\u3002'))

if __name__=='__main__':unittest.main()
