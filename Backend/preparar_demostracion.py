"""Genera un Backend_Demo independiente. No lee ni modifica la BD original."""
from datetime import datetime, timedelta, timezone
from getpass import getpass
from pathlib import Path
import shutil
import sqlite3
import tempfile
from uuid import uuid4

from auth import generar_hash_contrasena

USUARIOS = [
    ('admin', 'Airi', 'Pruebas', 'admin_pruebas', 'administrador'),
    ('tanaka', 'Kenta', 'Tanaka', 'tanaka', 'profesor'),
    ('yamamoto', 'Yuki', 'Yamamoto', 'yamamoto', 'profesor'),
    ('akira', 'Akira', 'Sato', '10001', 'alumno'),
    ('hana', 'Hana', 'Suzuki', '10002', 'alumno'),
    ('haruto', 'Haruto', 'Nakamura', '10003', 'alumno'),
    ('sakura', 'Sakura', 'Ito', '10004', 'alumno'),
]

def crear_datos(ruta, esquema, contrasena):
    ahora = datetime.now(timezone.utc)
    def fecha(dias=0, minutos=0):
        return (ahora + timedelta(days=dias, minutes=minutos)).isoformat(timespec='milliseconds').replace('+00:00', 'Z')
    def uid():
        return str(uuid4())
    ids = {clave: uid() for clave, *_ in USUARIOS}
    clases = {nivel: uid() for nivel in ('N5', 'N4')}
    tareas = {clave: uid() for clave in ('hiragana', 'saludos', 'katakana', 'lectura')}
    ruta.parent.mkdir(parents=True, exist_ok=False)
    with sqlite3.connect(ruta) as db:
        db.execute('PRAGMA foreign_keys=ON')
        db.executescript(esquema.read_text(encoding='utf-8'))
        for clave, nombre, apellido, usuario, rol in USUARIOS:
            db.execute('''INSERT INTO usuarios(id,nombre,apellidos,nombre_usuario,correo,contrasena_hash,rol,fecha_creacion)
                          VALUES(?,?,?,?,?,?,?,?)''', (ids[clave], nombre, apellido, usuario, f'{clave}@example.com', generar_hash_contrasena(contrasena), rol, fecha(-30)))
        for nivel, profe, nombre, descripcion, alumnos in [
            ('N5','tanaka','Japonés N5 — 日本語','Hiragana, katakana y conversación básica.', ('akira','hana','haruto')),
            ('N4','yamamoto','Japonés N4 — 日本語','Lectura, vocabulario y gramática elemental.', ('hana','sakura')),
        ]:
            db.execute('INSERT INTO clases(id,profesor_id,nombre,descripcion,fecha_creacion) VALUES(?,?,?,?,?)', (clases[nivel], ids[profe], nombre, descripcion, fecha(-29)))
            db.executemany('INSERT INTO matriculas(alumno_id,clase_id,fecha_matricula) VALUES(?,?,?)', [(ids[a], clases[nivel], fecha(-28)) for a in alumnos])
        ficha = '愛理教室 — Material de demostración\nHiragana: あ い う え お\nEscribe su lectura en romaji.\n'
        for clave, nivel, titulo, descripcion, publica, vence, adjunto in [
            ('hiragana','N5','Hiragana: las cinco vocales','Escribe las lecturas en romaji de あ い う え お.',-10,-3,('ficha_hiragana.txt',ficha.encode())),
            ('saludos','N5','Saludos y presentaciones','Escribe una presentación breve en japonés.',-5,7,None),
            ('katakana','N5','Práctica de katakana','Transcribe ア イ ウ エ オ.',-2,14,None),
            ('lectura','N4','Comprensión lectora','Traduce: 毎日日本語を勉強します。',-7,5,None),
        ]:
            nombre, contenido = adjunto or (None,None)
            db.execute('INSERT INTO tareas(id,clase_id,titulo,descripcion,fecha_publicacion,fecha_entrega,nombre_archivo,contenido_archivo) VALUES(?,?,?,?,?,?,?,?)', (tareas[clave],clases[nivel],titulo,descripcion,fecha(publica),fecha(vence),nombre,contenido))
        for clave, alumno, dia, nota, comentario, texto in [
            ('hiragana','akira',-6,9.0,'Muy bien. Repasa la escritura.','あ a\nい i\nう u\nえ e\nお o'),
            ('hiragana','hana',-5,10.0,'¡Excelente!','あ a\nい i\nう u\nえ e\nお o'),
            ('saludos','akira',-2,None,None,'はじめまして。アキラです。よろしくお願いします。'),
            ('saludos','haruto',-1,None,None,'はじめまして。ハルトです。'),
            ('lectura','hana',-3,8.5,'Buena comprensión.','Estudio japonés todos los días.'),
            ('lectura','sakura',-2,9.5,'Traducción precisa.','Estudio japonés cada día.'),
        ]:
            db.execute('INSERT INTO entregas(id,tarea_id,alumno_id,fecha_entrega,nombre_archivo,contenido_archivo,calificacion,comentario_profesor,fecha_calificacion) VALUES(?,?,?,?,?,?,?,?,?)', (uid(),tareas[clave],ids[alumno],fecha(dia),f'{clave}_{alumno}.txt',texto.encode(),nota,comentario,fecha(dia+1) if nota is not None else None))
        for alumno, partidas in {'akira':[('hiragana',8,-2),('katakana',7,-1),('mixto',9,0)], 'hana':[('hiragana',10,-2),('katakana',9,-1),('mixto',10,0)], 'haruto':[('hiragana',5,-3),('katakana',6,-1),('mixto',7,0)], 'sakura':[('hiragana',9,-3),('katakana',8,-2),('mixto',9,-1)]}.items():
            for modo, aciertos, dia in partidas:
                db.execute('INSERT INTO partidas(id,alumno_id,modalidad,fecha,aciertos,errores,puntos) VALUES(?,?,?,?,?,?,?)', (uid(),ids[alumno],modo,fecha(dia,-10),aciertos,10-aciertos,10*aciertos))
        for a,b,mensajes in [
            ('tanaka','akira',[('tanaka','こんにちは、アキラさん。 Ya tienes la ficha de hiragana.',True,False),('akira','ありがとうございます！ Muchas gracias.',True,False),('tanaka','Te envío el material de repaso.',False,True)]),
            ('hana','akira',[('hana','¿Practicamos los kana?',True,False),('akira','はい、もちろん！',False,False)]),
            ('yamamoto','sakura',[('sakura','Sensei, he enviado la traducción.',True,False),('yamamoto','Muy buen trabajo, Sakura.',False,False)]),
        ]:
            conv=uid()
            u1,u2=sorted((ids[a],ids[b]))
            db.execute('INSERT INTO conversaciones(id,usuario1_id,usuario2_id,fecha_creacion) VALUES(?,?,?,?)',(conv,u1,u2,fecha(-4)))
            for i,(remitente,texto,leido,adjunto) in enumerate(mensajes):
                mid=uid()
                db.execute('INSERT INTO mensajes(id,conversacion_id,remitente_id,texto,fecha_envio,fecha_lectura) VALUES(?,?,?,?,?,?)',(mid,conv,ids[remitente],texto,fecha(-1,i*5),fecha(-1,i*5+1) if leido else None))
                if adjunto:
                    db.execute('INSERT INTO adjuntos_mensajes(mensaje_id,nombre,contenido) VALUES(?,?,?)',(mid,'repaso_hiragana.txt',ficha.encode()))
        if db.execute('PRAGMA integrity_check').fetchone()[0] != 'ok' or db.execute('PRAGMA foreign_key_check').fetchall():
            raise RuntimeError('La base de demostración no supera la comprobación de integridad.')
        conteos = {tabla: db.execute(f'SELECT COUNT(*) FROM {tabla}').fetchone()[0] for tabla in ('usuarios','clases','matriculas','tareas','entregas','partidas','conversaciones','mensajes','adjuntos_mensajes','sesiones')}
    return conteos

def preparar(origen, contrasena):
    origen = origen.resolve()
    destino = origen.parent / 'Backend_Demo'
    if destino.exists() or destino.is_symlink():
        raise FileExistsError(f'Ya existe {destino}. No se sobrescribirá. Renómbralo antes de generar otro.')
    if not (8 <= len(contrasena) <= 128 and contrasena.strip()):
        raise ValueError('La contraseña debe tener entre 8 y 128 caracteres y no estar vacía.')
    with tempfile.TemporaryDirectory(prefix='.airi-demo-',dir=origen.parent) as tmp:
        copia = Path(tmp) / 'Backend_Demo'
        copia.mkdir()
        for p in origen.glob('*.py'):
            if p.name != Path(__file__).name:
                shutil.copy2(p,copia/p.name)
        for nombre in ('schema.sql','requirements.txt'):
            shutil.copy2(origen/nombre,copia/nombre)
        for nombre in ('routers','tests'):
            (copia/nombre).mkdir()
            for p in (origen/nombre).glob('*.py'):
                shutil.copy2(p,copia/nombre/p.name)
        conteos = crear_datos(copia/'data'/'airi_kyoshitsu.db',copia/'schema.sql',contrasena)
        if destino.exists() or destino.is_symlink():
            raise FileExistsError('El destino ya existe. No se sobrescribirá.')
        copia.rename(destino)
    return destino, conteos

if __name__ == '__main__':
    print('Generador de datos ficticios — uso local exclusivamente.')
    print('Se usará una contraseña común de demostración; no uses una contraseña personal.')
    try:
        clave = getpass('Contraseña de demostración: ')
        if clave != getpass('Repite la contraseña: '):
            raise ValueError('Las contraseñas no coinciden.')
        destino, conteos = preparar(Path(__file__).resolve().parent, clave)
        print(f'Creado: {destino}')
        for tabla, cantidad in conteos.items():
            print(f'{tabla}: {cantidad}')
        print('No se han copiado los datos originales. Accede con el correo indicado en las instrucciones.')
    except (OSError, ValueError, RuntimeError, sqlite3.Error) as error:
        raise SystemExit(f'No se ha completado la generación: {error}')
