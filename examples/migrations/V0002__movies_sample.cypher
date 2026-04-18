// V0002__movies_sample.cypher
// Seed a small Movies/People subgraph so queries have data to return.

MERGE (matrix:Movie {title: "The Matrix"})
  ON CREATE SET matrix.released = 1999, matrix.tagline = "Welcome to the Real World";

MERGE (keanu:Person {name: "Keanu Reeves"}) ON CREATE SET keanu.born = 1964;
MERGE (carrie:Person {name: "Carrie-Anne Moss"}) ON CREATE SET carrie.born = 1967;
MERGE (laurence:Person {name: "Laurence Fishburne"}) ON CREATE SET laurence.born = 1961;
MERGE (lana:Person {name: "Lana Wachowski"}) ON CREATE SET lana.born = 1965;

MERGE (keanu)-[:ACTED_IN {roles: ["Neo"]}]->(matrix);
MERGE (carrie)-[:ACTED_IN {roles: ["Trinity"]}]->(matrix);
MERGE (laurence)-[:ACTED_IN {roles: ["Morpheus"]}]->(matrix);
MERGE (lana)-[:DIRECTED]->(matrix);
