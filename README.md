# 부장님 몰래 주식하기

차트 바닥에서 사고 꼭대기에서 파는 원터치 도트 게임. 한 번 삐끗하면 끝, 그래도 산 집은 남는다.

- `index.html` 게임 전체. 난이도는 `CFG`, 집값은 `HOME`에서 바꾼다
- `config.js` 랭킹 연결 정보. Supabase 주소와 공개용(publishable) 키만 넣는다
- `schema.sql` 랭킹 DB 설정. Supabase SQL Editor에서 한 번 실행한다

`config.js`가 비어 있으면 랭킹 버튼 없이 혼자 하는 게임으로 동작한다.
