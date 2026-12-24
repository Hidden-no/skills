import glob
import hashlib
import json
import os
import sys

from voicevox_core import UserDictWord
from voicevox_core.blocking import Onnxruntime, OpenJtalk, Synthesizer, UserDict, VoiceModelFile

home, out = sys.argv[1], sys.argv[2]
job = json.load(sys.stdin)
os.makedirs(out, exist_ok=True)

words = UserDict()
for word in job["readings"]:
    words.add_word(UserDictWord(word["surface"], word["reading"], word.get("accent", 0), "PROPER_NOUN", word.get("priority", 8)))
jtalk = OpenJtalk(home + "/dictionary")
jtalk.use_user_dict(words)

library = sorted(glob.glob(home + "/runtime/lib/libvoicevox_onnxruntime.*"))[0]
synth = Synthesizer(Onnxruntime.load_once(filename=library), jtalk)
with VoiceModelFile.open(f"{home}/vvms/{job['model']}.vvm") as model:
    synth.load_voice_model(model)

result = []
for text in job["texts"]:
    query = synth.create_audio_query(text, job["style"])
    query.speed_scale = job["speed"]
    query.pre_phoneme_length = query.post_phoneme_length = 0.05
    pitches = [[mora.text, round(mora.pitch, 3)] for phrase in query.accent_phrases for mora in phrase.moras]
    spec = json.dumps([job["model"], job["style"], job["speed"], query.kana, pitches], ensure_ascii=False)
    key = hashlib.sha256(spec.encode()).hexdigest()[:16]
    path = f"{out}/{key}.wav"
    if not os.path.exists(path):
        with open(path + ".part", "wb") as file:
            file.write(synth.synthesis(query, job["style"]))
        os.replace(path + ".part", path)
    result.append({"text": text, "key": key, "reading": query.kana, "file": path})
print(json.dumps(result, ensure_ascii=False))
