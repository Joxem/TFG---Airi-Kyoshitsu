from dataclasses import dataclass
from schemas_juegos import Silabario, ModalidadKana
@dataclass(frozen=True)
class Kana:
    caracter: str
    romaji: str
    silabario: Silabario
    @property
    def id(self) -> str:
        return f"{self.silabario}-{self.caracter}"
HIRAGANA = (
    Kana("あ", "a", "hiragana"),
    Kana("い", "i", "hiragana"),
    Kana("う", "u", "hiragana"),
    Kana("え", "e", "hiragana"),
    Kana("お", "o", "hiragana"),
    Kana("か", "ka", "hiragana"),
    Kana("き", "ki", "hiragana"),
    Kana("く", "ku", "hiragana"),
    Kana("け", "ke", "hiragana"),
    Kana("こ", "ko", "hiragana"),
    Kana("さ", "sa", "hiragana"),
    Kana("し", "shi", "hiragana"),
    Kana("す", "su", "hiragana"),
    Kana("せ", "se", "hiragana"),
    Kana("そ", "so", "hiragana"),
    Kana("た", "ta", "hiragana"),
    Kana("ち", "chi", "hiragana"),
    Kana("つ", "tsu", "hiragana"),
    Kana("て", "te", "hiragana"),
    Kana("と", "to", "hiragana"),
    Kana("な", "na", "hiragana"),
    Kana("に", "ni", "hiragana"),
    Kana("ぬ", "nu", "hiragana"),
    Kana("ね", "ne", "hiragana"),
    Kana("の", "no", "hiragana"),
    Kana("は", "ha", "hiragana"),
    Kana("ひ", "hi", "hiragana"),
    Kana("ふ", "fu", "hiragana"),
    Kana("へ", "he", "hiragana"),
    Kana("ほ", "ho", "hiragana"),
    Kana("ま", "ma", "hiragana"),
    Kana("み", "mi", "hiragana"),
    Kana("む", "mu", "hiragana"),
    Kana("め", "me", "hiragana"),
    Kana("も", "mo", "hiragana"),
    Kana("や", "ya", "hiragana"),
    Kana("ゆ", "yu", "hiragana"),
    Kana("よ", "yo", "hiragana"),
    Kana("ら", "ra", "hiragana"),
    Kana("り", "ri", "hiragana"),
    Kana("る", "ru", "hiragana"),
    Kana("れ", "re", "hiragana"),
    Kana("ろ", "ro", "hiragana"),
    Kana("わ", "wa", "hiragana"),
    Kana("を", "wo", "hiragana"),
    Kana("ん", "n", "hiragana")
)
KATAKANA = (
    Kana("ア", "a", "katakana"),
    Kana("イ", "i", "katakana"),
    Kana("ウ", "u", "katakana"),
    Kana("エ", "e", "katakana"),
    Kana("オ", "o", "katakana"),
    Kana("カ", "ka", "katakana"),
    Kana("キ", "ki", "katakana"),
    Kana("ク", "ku", "katakana"),
    Kana("ケ", "ke", "katakana"),
    Kana("コ", "ko", "katakana"),
    Kana("サ", "sa", "katakana"),
    Kana("シ", "shi", "katakana"),
    Kana("ス", "su", "katakana"),
    Kana("セ", "se", "katakana"),
    Kana("ソ", "so", "katakana"),
    Kana("タ", "ta", "katakana"),
    Kana("チ", "chi", "katakana"),
    Kana("ツ", "tsu", "katakana"),
    Kana("テ", "te", "katakana"),
    Kana("ト", "to", "katakana"),
    Kana("ナ", "na", "katakana"),
    Kana("ニ", "ni", "katakana"),
    Kana("ヌ", "nu", "katakana"),
    Kana("ネ", "ne", "katakana"),
    Kana("ノ", "no", "katakana"),
    Kana("ハ", "ha", "katakana"),
    Kana("ヒ", "hi", "katakana"),
    Kana("フ", "fu", "katakana"),
    Kana("ヘ", "he", "katakana"),
    Kana("ホ", "ho", "katakana"),
    Kana("マ", "ma", "katakana"),
    Kana("ミ", "mi", "katakana"),
    Kana("ム", "mu", "katakana"),
    Kana("メ", "me", "katakana"),
    Kana("モ", "mo", "katakana"),
    Kana("ヤ", "ya", "katakana"),
    Kana("ユ", "yu", "katakana"),
    Kana("ヨ", "yo", "katakana"),
    Kana("ラ", "ra", "katakana"),
    Kana("リ", "ri", "katakana"),
    Kana("ル", "ru", "katakana"),
    Kana("レ", "re", "katakana"),
    Kana("ロ", "ro", "katakana"),
    Kana("ワ", "wa", "katakana"),
    Kana("ヲ", "wo", "katakana"),
    Kana("ン", "n", "katakana")
)
TODOS_LOS_KANA = HIRAGANA + KATAKANA
def obtener_kana(
    modalidad: ModalidadKana
) -> tuple[Kana, ...]:
    if modalidad == "hiragana":
        return HIRAGANA
    if modalidad == "katakana":
        return KATAKANA
    if modalidad == "mixto":
        return TODOS_LOS_KANA
    raise ValueError("La modalidad seleccionada no es válida")
def obtener_romaji(
    modalidad: ModalidadKana
) -> tuple[str, ...]:
    return tuple(
        sorted({
            kana.romaji
            for kana in obtener_kana(modalidad)
        })
    )
def buscar_kana(caracter: str) -> Kana | None:
    return next(
        (
            kana
            for kana in TODOS_LOS_KANA
            if kana.caracter == caracter
        ),
        None
    )
def comprobar_catalogo() -> bool:
    if len(HIRAGANA) != 46:
        return False
    if len(KATAKANA) != 46:
        return False
    if len(TODOS_LOS_KANA) != 92:
        return False
    if len({kana.id for kana in TODOS_LOS_KANA}) != 92:
        return False
    if len({kana.caracter for kana in TODOS_LOS_KANA}) != 92:
        return False
    if any(kana.silabario != "hiragana" for kana in HIRAGANA):
        return False
    if any(kana.silabario != "katakana" for kana in KATAKANA):
        return False
    romaji_hiragana = {kana.romaji for kana in HIRAGANA}
    romaji_katakana = {kana.romaji for kana in KATAKANA}
    if len(romaji_hiragana) != 46:
        return False
    if romaji_hiragana != romaji_katakana:
        return False
    return True