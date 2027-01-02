#!/usr/bin/env python3
import datetime, html, json, os, pathlib, random, re, readline, shlex, shutil, signal, subprocess, sys, tempfile, textwrap, threading, time, unicodedata, uuid

PROGRAMA = pathlib.Path(__file__).resolve()
EN_MACOS = sys.platform == "darwin"
DEBATES = pathlib.Path.home() / "misRepos/corral/tasks/bundungun-debate/debates"
AGENTES = {"vibe": "Vibe", "opencode": "OpenCode", "claude": "Claude"}
COLOR = {"vibe": "\033[38;5;215m", "opencode": "\033[38;5;117m", "claude": "\033[38;5;174m", "moderador": "\033[38;5;120m"}
NEGRITA, CURSIVA, TENUE, CODIGO, FIN = "\033[1m", "\033[3m", "\033[38;5;250m", "\033[38;5;186m", "\033[0m"
SEGUNDOS_POR_TURNO = 120
SEGUNDOS_DE_CORTESIA = 90  # para el último, cuando los otros dos ya han contestado
REPLICAS = 2
MODELOS_OPENCODE = {"zai-coding-plan/glm-5.4": "Z.ai", "opencode/deepseek-v4.1-flash-free": "un modelo gratuito de OpenCode"}  # por preferencia
RAZONAMIENTO_OPENCODE = {"zai-coding-plan/glm-5.4": "low"}
SIN_DELIBERAR = "Contesta directamente, sin deliberar antes: es una intervención hablada, no un análisis."

ESQUEMA_MARCOS = {"type": "object", "required": ["marcos"], "properties": {"marcos": {"type": "array", "minItems": 3, "maxItems": 3, "items": {
    "type": "object", "required": ["nombre", "mirada", "pregunta", "no_mira"],
    "properties": {c: {"type": "string"} for c in ("nombre", "mirada", "pregunta", "no_mira")}}}}}
ESQUEMA_TENSION = {"type": "object", "required": ["tension", *AGENTES],
    "properties": {c: {"type": "string"} for c in ("tension", *AGENTES)}}


class TurnoFallido(Exception):
    pass


def elegir_modelo():
    disponibles = subprocess.run(["opencode", "models"], text=True, capture_output=True, stdin=subprocess.DEVNULL).stdout.split()
    for modelo in MODELOS_OPENCODE:
        if modelo in disponibles:
            return modelo
    sys.exit(f"OpenCode no tiene ninguno de estos modelos: {', '.join(MODELOS_OPENCODE)}. Mira «opencode models» y «opencode auth list».")


def aviso(modelo):
    return f"Lo que escribas llega a Anthropic, a Mistral y a {MODELOS_OPENCODE[modelo]}: nada privado ni de alumnos."


def motivo(error):
    mensajes = re.findall(r'"message\\*":\s*\\*"([^"\\]+)', error)
    return mensajes[-1] if mensajes else error.strip()[-300:]


def ancho():
    return max(30, shutil.get_terminal_size().columns - 2)


def pintar(texto):
    lineas, en_codigo = [], False
    for linea in texto.splitlines():
        if linea.startswith("```"):
            en_codigo = not en_codigo
            continue
        if en_codigo:
            lineas.append(f"{CODIGO}  {linea}{FIN}")
            continue
        if linea == "---":
            lineas.append(f"{TENUE}{'─' * ancho()}{FIN}")
            continue
        titulo = re.match(r"#+ (.*)", linea)
        if titulo:
            linea = f"**{titulo.group(1)}**"
        sangria = "  " if re.match(r"\s*([-*]|\d+[.)]) ", linea) else ""
        for trozo in textwrap.wrap(linea, ancho(), subsequent_indent=sangria) or [""]:
            lineas.append(trozo)
    salida = "\n".join(lineas)
    salida = re.sub(r"\*\*(.+?)\*\*", rf"{NEGRITA}\1{FIN}", salida, flags=re.S)
    salida = re.sub(r"(?<![\w*])\*([^\s*](?:[^*\n]|\n(?!\n))*?)\*(?![\w*])", rf"{CURSIVA}\1{FIN}", salida)
    return re.sub(r"`((?:[^`\n]|\n(?!\n))+)`", rf"{CODIGO}\1{FIN}", salida)


def entorno():
    limpio = {k: v for k, v in os.environ.items()
              if not re.match(r"(CLAUDECODE|CLAUDE_CODE_.*|CLAUDE_PID|CLAUDE_EFFORT|AI_AGENT)$", k)}
    limpio.update(CLAUDE_CODE_DISABLE_AUTO_MEMORY="1", CLAUDE_CODE_DISABLE_CLAUDE_MDS="1",
                  OPENCODE_DISABLE_CLAUDE_CODE_PROMPT="1", BUN_JSC_forceRAMSize="1000000000")
    return limpio


class Conversacion:
    def __init__(self, motor, taller, modelo=None):
        self.motor, self.taller, self.modelo = motor, taller, modelo
        self.carpeta = pathlib.Path(tempfile.mkdtemp(dir=taller, prefix=f"{motor}-"))
        self.id, self.empezada, self.plazo = str(uuid.uuid4()), False, 0

    def decir(self, mensaje, esquema=None, insistir=False):
        self.plazo = time.time() + SEGUNDOS_POR_TURNO
        for intento in (1, 2):
            try:
                respuesta = getattr(self, f"_{self.motor}")(mensaje, esquema)
                self.empezada = True
                return respuesta
            except TurnoFallido:
                if not self.empezada and self.motor != "opencode":
                    self.id = str(uuid.uuid4())
                sin_tiempo = time.time() >= self.plazo
                if intento == 2 or sin_tiempo and not insistir:
                    raise
                if sin_tiempo:
                    self.plazo = time.time() + SEGUNDOS_POR_TURNO

    def acortar(self, segundos):
        self.plazo = min(self.plazo, time.time() + segundos)

    def _ejecutar(self, orden, **extra):
        proceso = subprocess.Popen(orden, cwd=self.carpeta, env=entorno() | {"PWD": str(self.carpeta)} | extra, text=True, start_new_session=True,
                                   stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        inicio = time.time()
        while True:
            try:
                salida, error = proceso.communicate(timeout=0.5)
                break
            except subprocess.TimeoutExpired:
                if time.time() < self.plazo:
                    continue
            try:
                os.killpg(proceso.pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass
            raise TurnoFallido(f"no ha contestado en {int(time.time() - inicio)} segundos")
        if proceso.returncode or not salida.strip():
            raise TurnoFallido(motivo(error or salida) or "respuesta vacía")
        return salida.strip()

    def _claude(self, mensaje, esquema):
        orden = ["claude", "-p", mensaje, "--resume" if self.empezada else "--session-id", self.id, "--tools", "", "--safe-mode"]
        if not esquema:
            return self._ejecutar(orden)
        salida = self._ejecutar([*orden, "--output-format", "json", "--json-schema", json.dumps(esquema)])
        try:
            return json.loads(salida)["structured_output"]
        except (ValueError, KeyError, TypeError):
            raise TurnoFallido("el moderador no ha contestado con el formato pedido")

    def _vibe(self, mensaje, esquema):
        casa = self.taller / "casa-vibe"
        return self._ejecutar(["vibe", "-p", mensaje, "--resume" if self.empezada else "--session-id", self.id,
                               "--trust", "--approval-policy", "ask", "--max-turns", "3"], VIBE_HOME=str(casa))

    def _opencode(self, mensaje, esquema):
        orden = ["opencode", "run", "-m", self.modelo, "--agent", "plan", "--format", "json", "--title", "debate"]
        if shutil.which("systemd-run"):
            orden = ["systemd-run", "--user", "--scope", "-q", "-p", "MemoryMax=3G", *orden]
        if self.modelo in RAZONAMIENTO_OPENCODE:
            orden += ["--variant", RAZONAMIENTO_OPENCODE[self.modelo]]
            mensaje += f"\n\n{SIN_DELIBERAR}"
        if self.empezada:
            orden += ["-s", self.id]
        textos, fallo = [], ""
        for linea in self._ejecutar([*orden, mensaje], XDG_CONFIG_HOME=str(self.taller / "config")).splitlines():
            try:
                evento = json.loads(linea)
            except ValueError:
                continue
            self.id = evento.get("sessionID", self.id)
            parte = evento.get("part", {})
            if parte.get("type") == "text":
                textos.append(parte["text"])
            elif evento.get("type") == "error":
                fallo = motivo(linea)
        if not textos:
            raise TurnoFallido(fallo or "respuesta vacía")
        return "\n".join(textos).strip()


def copiar_configuracion_opencode(destino):
    # Entera, salvo las normas personales: si le falta una parte, OpenCode entra a veces en un bucle y no contesta
    for origen in (pathlib.Path.home() / ".config/opencode").glob("*"):
        if origen.name == "node_modules":
            (destino / origen.name).symlink_to(origen)
        elif origen.is_file() and origen.name != "AGENTS.md":
            shutil.copy(origen, destino)


def preparar_taller():
    taller = pathlib.Path(tempfile.mkdtemp(prefix="debate-")).resolve()
    (taller / "casa-vibe").mkdir()
    (taller / "config/opencode").mkdir(parents=True)
    for origen, destino in ((".vibe/config.toml", "casa-vibe"), (".vibe/auth_mechanism.json", "casa-vibe")):
        if (pathlib.Path.home() / origen).is_file():
            shutil.copy(pathlib.Path.home() / origen, taller / destino)
    copiar_configuracion_opencode(taller / "config/opencode")
    if (pathlib.Path.home() / ".vibe/.env").is_file():
        (taller / "casa-vibe/.env").symlink_to(pathlib.Path.home() / ".vibe/.env")
    return taller


def contratar_limpieza(taller):
    return subprocess.Popen([sys.executable, __file__, "limpiar", str(taller)], start_new_session=True, stdin=subprocess.PIPE,
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def carpetas_segun_proc():
    for proceso in pathlib.Path("/proc").glob("[0-9]*"):
        try:
            yield int(proceso.name), os.readlink(proceso / "cwd")
        except OSError:
            continue


def carpetas_segun_lsof():
    orden = ["/usr/sbin/lsof", "-a", "-d", "cwd", "-u", str(os.getuid()), "-F", "pn"]
    pid = None
    for linea in subprocess.run(orden, text=True, errors="replace", capture_output=True).stdout.splitlines():
        if linea.startswith("p"):
            pid = int(linea[1:])
        elif linea.startswith("n"):
            yield pid, linea[1:]


def procesos_en(taller):
    carpetas = carpetas_segun_lsof() if EN_MACOS else carpetas_segun_proc()
    return (pid for pid, carpeta in carpetas if pathlib.Path(carpeta).is_relative_to(taller))


def limpiar(taller):
    sys.stdin.read()
    for _ in range(3):
        for pid in procesos_en(taller):
            try:
                os.kill(pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        time.sleep(0.3)
    rastro = re.sub(r"[^A-Za-z0-9]", "-", str(taller))
    for conversaciones in (pathlib.Path.home() / ".claude/projects").glob(f"{rastro}-*"):
        shutil.rmtree(conversaciones, ignore_errors=True)
    for carpeta, _, _ in os.walk(taller):
        os.chmod(carpeta, 0o700)
    shutil.rmtree(taller, ignore_errors=True)


class Debate:
    def __init__(self, carpeta, tema, modelo):
        self.carpeta, self.tema, self.acta = carpeta, tema, []
        self.taller = preparar_taller()
        self.limpieza = contratar_limpieza(self.taller)
        self.moderador = Conversacion("claude", self.taller)
        self.mesa = {a: Conversacion(a, self.taller, modelo) for a in AGENTES}
        self.marcos, self.avisos = {}, []

    def panel(self, agente, texto):
        with open(self.carpeta / f"{agente}.panel", "a") as panel:
            panel.write(texto + "\n\n")

    def estado(self, agente, texto):
        (self.carpeta / f"{agente}.estado").write_text(texto)

    def anotar(self, titulo, texto):
        self.acta.append(f"## {titulo}\n\n{texto}\n")
        (self.carpeta / "debate.md").write_text(f"# Debate\n\n{self.tema}\n\n" + "\n---\n\n".join(self.acta))

    def papel(self, agente):
        return self.marcos[agente]["nombre"]

    def nombre(self, agente):
        return f"{self.marcos[agente]['nombre']} ({AGENTES[agente]})"

    def moderar(self, mensaje, esquema=None, espera="El moderador piensa"):
        with Espera(espera):
            return self.moderador.decir(mensaje, esquema, insistir=True)

    def proponer_marcos(self, objecion=""):
        peticion = f"""Preparas una mesa redonda técnica con tres críticos sobre este tema:

{self.tema}

Propón tres marcos, cada uno un modo fijo de mirar, con restricciones deliberadas. Regla de oro: tensión, no complementariedad. Cómo repartir:
- Si el tema enumera tres opciones, cada marco defiende una distinta, con un criterio propio que los otros no compartan. Ninguna opción se queda sin defensor.
- Si enumera más de tres, elige las tres que más choquen.
- Si enumera dos, o es una pregunta de sí o no, dos marcos defienden respuestas opuestas y el tercero cuestiona lo que ambos dan por supuesto.
- Si es una pregunta abierta, tres respuestas incompatibles entre sí.
Todos se mojan: también el que cuestiona la pregunta tiene que acabar dando una respuesta. Que sean posturas defendibles por gente seria, no caricaturas. No opines sobre el tema.
Campos: nombre (dos o tres palabras, con artículo), mirada (qué defiende, dos frases), pregunta (su pregunta permanente), no_mira (su punto ciego deliberado). Español llano."""
        if objecion:
            peticion = f"La persona que convoca el debate pide cambiar los marcos: {objecion}\nDevuelve los tres de nuevo."
        marcos = self.moderar(peticion, ESQUEMA_MARCOS, "El moderador reparte los papeles")["marcos"]
        sorteo = dict(zip(random.sample(list(AGENTES), len(AGENTES)), marcos))
        self.marcos = {a: sorteo[a] for a in AGENTES}

    def presentar(self, agente):
        m = self.marcos[agente]
        return f"""Eres uno de los críticos de una mesa redonda técnica. Tu marco define desde dónde miras y qué no miras. Es una restricción deliberada: no salgas de él para buscar consenso ni cedas por amabilidad, pero reconoce lo que no puedas contestar. Responde solo con texto, sin usar herramientas, en español llano.

TU MARCO: {m['nombre']}. {m['mirada']}
Pregunta permanente: {m['pregunta']}
No miras: {m['no_mira']}

TEMA
{self.tema}
"""

    def ronda(self, titulo, encargo, preguntas=None, contesta=False):
        respuestas = {}
        entrada = "**Responde:** " if preguntas or contesta else f"---\n# {titulo}\n\n"

        def turno(agente):
            self.estado(agente, f"pensando {time.time()}")
            mensaje = encargo(agente)
            if not self.mesa[agente].empezada:
                mensaje = f"{self.presentar(agente)}\n{mensaje}"
            try:
                respuestas[agente] = self.mesa[agente].decir(mensaje)
                self.panel(agente, entrada + respuestas[agente])
            except TurnoFallido as fallo:
                self.panel(agente, f"{entrada}**No ha podido contestar:** {fallo}")
                self.avisos.append(f"{AGENTES[agente]} no ha contestado en «{titulo}»")
            finally:
                self.estado(agente, "")

        hilos = {a: threading.Thread(target=turno, args=(a,), daemon=True) for a in AGENTES}
        acortado = False
        with Espera(f"{titulo}: hablan los tres") as espera:
            for hilo in hilos.values():
                hilo.start()
            while faltan := [a for a in AGENTES if hilos[a].is_alive()]:
                if len(faltan) < len(AGENTES):
                    espera.texto = f"{titulo}: falta {' y '.join(AGENTES[a] for a in faltan)}"
                if len(faltan) == 1 and len(respuestas) == 2 and not acortado:
                    self.mesa[faltan[0]].acortar(SEGUNDOS_DE_CORTESIA)
                    acortado = True
                hilos[faltan[0]].join(0.2)
        for aviso in self.avisos:
            print(f"{NEGRITA}{aviso}.{FIN}")
        self.avisos.clear()
        if len(respuestas) < 2:
            raise TurnoFallido("han contestado menos de dos agentes; así no hay debate")
        respuestas = {a: respuestas[a] for a in AGENTES if a in respuestas}
        for agente in respuestas:
            pregunta = f"> **Le preguntan:** {preguntas[agente]}\n\n" if preguntas else ""
            self.anotar(f"{self.nombre(agente)}: {titulo.lower()}", pregunta + respuestas[agente])
        return "\n\n".join(f"<{self.papel(a)}>\n{t}\n</{self.papel(a)}>" for a, t in respuestas.items())

    def buscar_tension(self, lecturas, palabra):
        papeles = "; ".join(f"{a} = {self.papel(a)}" for a in AGENTES)
        intervencion = f"\nLa persona que decide dijo antes de esta ronda, y cuenta más que nada: {palabra}\n" if palabra else ""
        tension = self.moderar(f"""Moderas la mesa. No opinas sobre el tema, no buscas consenso y no declaras ganador: localizas dónde chocan de verdad y avivas el fuego. No repitas choques ya agotados.
{intervencion}
{lecturas}

Campos: tension (el choque principal, en una frase) y, para cada crítico, una pregunta incómoda de dos o tres frases que apunte a su punto ciego y que no pueda esquivar. Claves: {papeles}. Habla a cada uno por su papel. Español llano.""", ESQUEMA_TENSION)
        texto = f"**Dónde chocan:** {tension['tension']}"
        self.anotar("Moderador", texto)
        preguntas = "\n\n".join(f"**A {self.marcos[a]['nombre']}:** {tension[a]}" for a in AGENTES)
        print("\n" + pintar(f"---\n{texto}\n\n{preguntas}") + "\n")
        return tension

    def ultima_ronda(self, dicho, palabra):
        self.anotar("Manuel", palabra)
        for agente in AGENTES:
            self.panel(agente, f"---\n# Última ronda\n\n**Manuel dice:** {palabra}")
        return self.ronda("Última ronda", lambda a: f"""Esto se ha dicho en la mesa (tú eres {self.papel(a)}):

{dicho}

LA PERSONA QUE DECIDE PIDE UNA ÚLTIMA RESPUESTA ANTES DEL CIERRE:
{palabra}

Contéstale desde tu marco, con un caso concreto, con franqueza y sin darle la razón por cortesía. Di si eso refuerza o debilita lo que has defendido. Máximo 150 palabras.""", contesta=True)

    def cerrar(self, replicas, palabra):
        intervencion = f"\nLa persona que decide dijo: {palabra}\n" if palabra else ""
        cierre = self.moderar(f"""Últimas intervenciones:

{replicas}
{intervencion}
Cierra el debate para la persona que tiene que decidir, sin declarar ganador ni proponer solución: 1) qué cedió cada uno; 2) qué quedó sin contestar; 3) qué supuesto compartieron todos sin cuestionarlo; 4) la decisión concreta que le toca, en una pregunta. Máximo 200 palabras, en español llano.""", espera="El moderador cierra")
        self.anotar("Moderador, cierre", cierre)
        print("\n" + pintar("# Cierre\n\n" + cierre) + "\n")

    def celebrar(self):
        self.proponer_marcos()
        while True:
            print("\n" + pintar("\n\n".join(f"**{self.nombre(a)}.** {m['mirada']} No mira: {m['no_mira']}" for a, m in self.marcos.items())) + "\n")
            objecion = preguntar("Intro para empezar, o di qué cambiarías de los papeles")
            if not objecion:
                break
            self.proponer_marcos(objecion)
        for agente, marco in self.marcos.items():
            self.panel(agente, f"# {self.nombre(agente)}\n\n{marco['mirada']}")
        self.anotar("Papeles", "\n\n".join(f"**{self.nombre(a)}.** {m['mirada']} No mira: {m['no_mira']}" for a, m in self.marcos.items()))

        dicho = self.ronda("A ciegas", lambda _: "Aún no has leído a los otros. Escribe tu lectura desde tu marco, con un ejemplo concreto. Máximo 180 palabras.")
        palabra = ""
        for numero in range(1, REPLICAS + 1):
            tension = self.buscar_tension(dicho, palabra)
            palabra = preguntar("Tu turno: Intro para seguir, escribe algo para la mesa, o «fin» para cerrar")
            if palabra.lower() == "fin":
                palabra = ""
                self.anotar("Preguntas sin respuesta", "\n\n".join(f"**{self.nombre(a)}:** {tension[a]}" for a in AGENTES))
                break
            if palabra:
                self.anotar("Manuel", palabra)
            for agente in AGENTES:
                comentario = f"\n\n**Manuel dice:** {palabra}" if palabra else ""
                self.panel(agente, f"---\n# Réplica {numero}\n\n**Le preguntan:** {tension[agente]}{comentario}")
            interviene = f"\nHA INTERVENIDO LA PERSONA QUE DECIDE. Contéstale también, con franqueza y sin darle la razón por cortesía:\n{palabra}\n" if palabra else ""
            dicho = self.ronda(f"Réplica {numero}", lambda a: f"""Esto se ha dicho en la mesa (tú eres {self.papel(a)}):

{dicho}

El choque, según el moderador: {tension['tension']}
TU PREGUNTA: {tension[a]}
{interviene}
Contesta primero a tu pregunta, sin esquivarla. Después ataca el argumento más fuerte de otro, no el más débil, con un caso concreto en el que falle. No ataques lo que ya hayan reconocido ni repitas lo que ya dijiste. Si algo te obliga a ceder, di exactamente qué. Máximo 180 palabras.""", tension)
        else:
            ultima = preguntar("Escribe algo y los tres lo contestan antes del cierre, o Intro para cerrar")
            if ultima:
                palabra = ultima
                dicho = self.ultima_ronda(dicho, palabra)
        self.cerrar(dicho, palabra)


class Espera:
    def __init__(self, texto):
        self.texto, self.fin = texto, threading.Event()

    def __enter__(self):
        self.hilo = threading.Thread(target=self._girar, daemon=True)
        self.hilo.start()
        return self

    def _girar(self):
        inicio = time.time()
        while not self.fin.wait(0.5):
            print(f"\r\033[K{TENUE}{self.texto}… {int(time.time() - inicio)} s{FIN}", end="", flush=True)

    def __exit__(self, *_):
        self.fin.set()
        self.hilo.join()
        print("\r\033[K", end="", flush=True)


def preguntar(texto):
    print(f"{COLOR['moderador']}{NEGRITA}{pintar(texto)}{FIN}")
    return input("> ").strip()


ESTILO = """
body { font: 450 22px/1.6 system-ui, sans-serif; max-width: 46rem; margin: 2rem auto; padding: 0 1rem; color: #1d1d1f; background: #fff }
h1 { font-size: 2.1rem; line-height: 1.2 }
h2 { font-size: 1.6rem; margin-top: 2rem }
strong { font-weight: 800; color: #a3330b }
hr { border: 0; border-top: 2px solid #bbb; margin: 2.5rem 0 }
blockquote { margin: .5rem 0 1.5rem; padding: .6rem 1.2rem; border-left: 5px solid #a3330b; background: #f7efe9 }
pre { background: #f1f1ee; padding: 1rem; overflow-x: auto; font-size: 18px; line-height: 1.5 }
code { font-family: 'JetBrainsMono Nerd Font Mono', monospace; font-weight: 600; font-size: .88em }
pre code { font-size: 1em }
@media (prefers-color-scheme: dark) {
  body { background: #161616; color: #eee }
  strong { color: #ffab7a }
  blockquote { background: #2a211c; border-color: #ffab7a }
  pre { background: #262626 }
  hr { border-color: #555 }
}
"""


def pagina_web(acta, tema):
    formato = "markdown-yaml_metadata_block-smart-raw_html+lists_without_preceding_blankline"
    cuerpo = subprocess.run(["pandoc", "-f", formato, "-t", "html", "--no-highlight"], input=acta, text=True, capture_output=True, check=True).stdout
    return f'<!doctype html><html lang="es"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>{html.escape(tema)}</title><style>{ESTILO}</style>{cuerpo}</html>'


def dirigir(carpeta):
    print(f"\033]0;Moderador y tú\007{COLOR['moderador']}{NEGRITA}MODERADOR Y TÚ{FIN}\n")
    tema = (carpeta / "tema.md").read_text().strip()
    modelo = (carpeta / "modelo").read_text()
    print(f"{TENUE}{pintar(aviso(modelo))}{FIN}\n")
    print("\n" + pintar(f"**Tema:** {tema}") + "\n")
    debate = Debate(carpeta, tema, modelo)
    try:
        debate.celebrar()
    except TurnoFallido as fallo:
        print(f"\n{NEGRITA}El debate se ha parado:{FIN} {fallo}\n")
    finally:
        debate.limpieza.communicate()
    acta = carpeta / "debate.md"
    if acta.exists():
        print(pintar(f"Acta completa: {acta}") + "\n")
        if shutil.which("pandoc") and preguntar("¿La abro en el navegador? s, o Intro para no").lower().startswith("s"):
            pagina = carpeta / "debate.html"
            pagina.write_text(pagina_web(acta.read_text(), tema))
            subprocess.Popen(["open" if EN_MACOS else "xdg-open", str(pagina)], start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def mirar(carpeta, agente):
    panel, estado = carpeta / f"{agente}.panel", carpeta / f"{agente}.estado"
    visto = None
    print("\033[?25l", end="")
    while not (carpeta / "cerrado").exists():
        texto = panel.read_text() if panel.exists() else ""
        pensando = estado.read_text() if estado.exists() else ""
        ahora = (texto, bool(pensando), shutil.get_terminal_size())
        if ahora != visto:
            papel = re.match(r"# (.+)", texto)
            print(f"\033]0;{papel.group(1) if papel else AGENTES[agente]}\007", end="")
            print("\033[3J\033[2J\033[H" + f"{COLOR[agente]}{NEGRITA}{AGENTES[agente].upper()}{FIN}\n\n" + (pintar(texto) if texto else f"{TENUE}Esperando papel…{FIN}"))
            visto = ahora
        if pensando:
            print(f"\r\033[K{TENUE}Pensando… {int(time.time() - float(pensando.split()[1]))} s{FIN}", end="", flush=True)
        time.sleep(0.5)


def configuracion_terminator(carpeta, tema):
    original = pathlib.Path.home() / ".config/terminator/config"
    perfiles = re.search(r"^\[profiles\].*?(?=^\[layouts\])", original.read_text(), re.S | re.M) if original.exists() else None
    ordenes = {"moderador": f"dirigir '{carpeta}'", **{a: f"mirar '{carpeta}' {a}" for a in AGENTES}}

    titulo = textwrap.shorten(tema.replace('"', "'"), 120, placeholder="…")

    identificadores = {nombre: uuid.uuid4().urn for nombre in ordenes}

    def terminal(nombre, padre, orden):
        return f"""    [[[{nombre}]]]
      type = Terminal
      uuid = {identificadores[nombre]}
      parent = {padre}
      order = {orden}
      profile = default
      command = '''bash -c "[ -s ~/.nvm/nvm.sh ] && . ~/.nvm/nvm.sh; python3 '{PROGRAMA}' {ordenes[nombre].replace("'", '')}"'''
"""
    return f"""[global_config]
  inactive_color_offset = 1.0
{perfiles.group(0) if perfiles else "[profiles]"}
[layouts]
  [[debate]]
    [[[ventana]]]
      type = Window
      parent = ""
      order = 0
      maximised = True
      size = 1920, 1008
      title = "{titulo}"
      last_active_term = {identificadores["moderador"]}
    [[[columnas]]]
      type = HPaned
      parent = ventana
      order = 0
      ratio = 0.5
    [[[izquierda]]]
      type = VPaned
      parent = columnas
      order = 0
      ratio = 0.5
    [[[derecha]]]
      type = VPaned
      parent = columnas
      order = 1
      ratio = 0.5
{terminal("moderador", "izquierda", 0)}{terminal("claude", "izquierda", 1)}{terminal("vibe", "derecha", 0)}{terminal("opencode", "derecha", 1)}[plugins]
"""


def abrir_terminator(carpeta, tema):
    configuracion = carpeta / "terminator.conf"
    configuracion.write_text(configuracion_terminator(carpeta, tema))
    subprocess.Popen(["terminator", "-u", "-g", str(configuracion), "-l", "debate"], env=entorno(), start_new_session=True,
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=open(carpeta / "terminator.log", "w"))


PANELES_ITERM = """
on run argv
    tell application "iTerm"
        activate
        set ventana to (create window with default profile command (item 1 of argv))
        set zoomed of ventana to true
        set moderador to current session of current tab of ventana
        tell moderador to set vibe to (split vertically with default profile command (item 2 of argv))
        tell moderador to split horizontally with default profile command (item 3 of argv)
        tell vibe to split horizontally with default profile command (item 4 of argv)
        tell moderador to select
    end tell
end run
"""


def abrir_iterm(carpeta):
    def panel(*orden):
        return shlex.join(["/usr/bin/env", f"PATH={os.environ['PATH']}", sys.executable, str(PROGRAMA), *orden])

    ordenes = [panel("dirigir", str(carpeta)), *(panel("mirar", str(carpeta), a) for a in ("vibe", "claude", "opencode"))]
    apertura = subprocess.run(["osascript", "-", *ordenes], input=PANELES_ITERM, text=True, capture_output=True)
    if apertura.returncode:
        sys.exit(f"No se ha podido abrir iTerm2: {apertura.stderr.strip()}")


def falta_terminal():
    if EN_MACOS:
        return [] if subprocess.run(["open", "-Ra", "iTerm"], capture_output=True).returncode == 0 else ["iTerm2"]
    return [] if shutil.which("terminator") else ["terminator"]


def abrir(tema):
    faltan = falta_terminal() + [p for p in ("claude", "vibe", "opencode") if not shutil.which(p)]
    if faltan:
        sys.exit(f"Falta instalar: {', '.join(faltan)}.")
    modelo = elegir_modelo()
    print(f"OpenCode usa {modelo}. {aviso(modelo)}\n")
    if not tema:
        tema = preguntar("¿Sobre qué debatimos? Plantea la pregunta sin decir tu postura")
    if not tema:
        sys.exit("Sin tema no hay debate.")
    llano = unicodedata.normalize("NFD", tema.lower()).encode("ascii", "ignore").decode()
    resumen = "-".join(re.findall(r"[a-z0-9]+", llano)[:6]) or "debate"
    carpeta = DEBATES / f"{datetime.datetime.now():%Y-%m-%d-%H%M%S}-{resumen}"
    carpeta.mkdir(parents=True)
    (carpeta / "tema.md").write_text(tema)
    (carpeta / "modelo").write_text(modelo)
    if EN_MACOS:
        abrir_iterm(carpeta)
    else:
        abrir_terminator(carpeta, tema)
    print(f"Debate abierto. Se guarda en {carpeta}")


def main():
    orden, *resto = sys.argv[1:] or ["abrir"]
    if orden == "dirigir":
        carpeta = pathlib.Path(resto[0])
        try:
            dirigir(carpeta)
        except (KeyboardInterrupt, EOFError):
            print("\nDebate interrumpido.")
        finally:
            (carpeta / "cerrado").touch()
    elif orden == "limpiar":
        limpiar(pathlib.Path(resto[0]))
    elif orden == "mirar":
        try:
            mirar(pathlib.Path(resto[0]), resto[1])
            input()
        except (KeyboardInterrupt, EOFError):
            pass
    else:
        tema = " ".join(resto if orden == "abrir" else sys.argv[1:])
        abrir(pathlib.Path(tema).read_text().strip() if tema.endswith(".md") and pathlib.Path(tema).is_file() else tema)


main()
