import dsvFormat from './vendor/d3-dsv/dsv.js';

const csv = dsvFormat(',');

export function matchingObservationCsv(snapshot, observations) {
  const remaining = new Set(observations.map(([type, id]) => `${type}:${id}`));
  let typeColumn, idColumn;
  const rows = csv.parseRows(snapshot, (row, index) => {
    if (index === 0) {
      typeColumn = row.indexOf('result_type');
      idColumn = row.indexOf('id');
      if (typeColumn < 0 || idColumn < 0) throw new Error('Missing observation identifiers');
      return row;
    }
    if (remaining.delete(`${row[typeColumn]}:${row[idColumn]}`)) return row;
  });
  if (!rows.length || remaining.size) throw new Error('Incomplete observation snapshot');
  return csv.formatRows(rows) + '\n';
}
