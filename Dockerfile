FROM python:3.8-slim-bookworm

ENV WORKDIR /home/app
WORKDIR $WORKDIR

RUN apt-get update \
  && apt-get install --no-install-recommends --no-install-suggests -y apt-utils \
  && apt-get install --no-install-recommends --no-install-suggests -y gcc bzip2 git curl libpq-dev gettext \
  libgdal-dev python3-cffi python3-gdal vim

RUN apt-get install make

ENV PIP_NO_CACHE_DIR=1
RUN pip install -U pip==21.2.2 setuptools==57.4.0
RUN pip install poetry==1.2.2
RUN pip install gunicorn==19.9.0
RUN pip install gevent==21.12.0
RUN pip install psycopg2-binary
RUN apt-get install -y libjpeg-dev libgpgme-dev linux-libc-dev musl-dev libffi-dev libssl-dev
ENV LIBRARY_PATH=/lib:/usr/lib

COPY pyproject.toml pyproject.toml
COPY poetry.lock poetry.lock

RUN poetry config virtualenvs.create false \
  && poetry install --no-interaction --no-ansi

COPY . .

RUN chmod +x ./entrypoint.sh
ENTRYPOINT [ "./entrypoint.sh" ]
