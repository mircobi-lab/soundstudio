FROM python:3.10-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends ffmpeg build-essential libsndfile1 \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /srv
COPY requirements.txt requirements-advanced.txt ./
RUN pip install --no-cache-dir -r requirements.txt
ARG WITH_ADVANCED=0
RUN if [ "$WITH_ADVANCED" = "1" ]; then pip install --no-cache-dir -r requirements-advanced.txt; fi

# Scarica in anticipo i modelli, così la prima analisi non attende il download
ARG WHISPER_MODEL=small
ENV WHISPER_MODEL=${WHISPER_MODEL}
RUN python -c "import whisper, os; whisper.load_model(os.environ['WHISPER_MODEL'])"

COPY app ./app
ENV SOUNDSTUDIO_DATA=/data/jobs
EXPOSE 8000
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
