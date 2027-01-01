"""The words and signs of loudness that Theory asks for, as they stand in scores (make-hand-passages.py, count-signs.py)."""
import re
# Their names are parts of the names of questions, which have no spaces.
WORDS = {'rit.': r'^(poco |molto )?(rit|ritard|ritardando|rall|rallentando)\b', 'a_tempo': r'^a tempo\b|^tempo (i|1|primo)\b', 'cresc.': r'^(poco |molto )?cresc(endo)?\b', 'dim.': r'^(poco |molto )?(dim|dimin|diminuendo|decresc|decrescendo)\b', 'dolce': r'^dolce\b',
         'legato': r'^(sempre |molto )?legato\b', 'espress.': r'^(molto )?espress(ivo)?\b|^con espress', 'cantabile': r'^cantabile\b|^cantando\b', 'leggiero': r'^legg(iero|ieramente|iermente|ero|\.|$)', 'marcato': r'^(ben )?(marcato|marc)\b', 'staccato': r'^(sempre )?stacc(ato)?\b',
         'sostenuto': r'^(sost|sosten|sostenuto)\b', 'accel.': r'^(poco )?(accel|accelerando|stringendo|string)\b', 'più_mosso': r'^(poco |un poco )?pi[uù] mosso', 'meno_mosso': r'^(poco |un poco )?meno mosso', 'sotto_voce': r'^sotto voce|^mezza voce', 'una_corda': r'^una corda|^u\. ?c\b',
         'tre_corde': r'^tre corde|^t\. ?c\b', 'agitato': r'^agitato', 'morendo': r'^(morendo|smorz(ando)?|perdendosi)\b', 'ten.': r'^ten(uto)?\b', 'simile': r'^(sim|simile)\b', 'tranquillo': r'^tranquillo', 'con_fuoco': r'^con fuoco', 'grazioso': r'^graz(ioso)?\b',
         'm.d.': r'^(m\. ?d|r\. ?h)\b', 'm.s.': r'^(m\. ?[sg]|l\. ?h)\b', 'rubato': r'^(tempo |poco )?rubato\b', 'allargando': r'^allarg(ando)?\b', 'subito': r'^sub(ito)?\b', 'poco_a_poco': r'^poco a poco\b', 'con_pedale': r'^con ped', 'senza_pedale': r'^senza ped'}
LOUD = ('p', 'f', 'mf', 'mp', 'pp', 'ff', 'sf', 'fp', 'fff', 'ppp', 'sfz', 'fz', 'sfp', 'rf')
def words(text):
    """The names of those with which a text of the score begins."""
    plain = text.strip().lower().strip('( )').rstrip('.')
    return [name for name, own in WORDS.items() if len(plain) <= 28 and re.search(own, plain)]
