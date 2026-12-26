"""The level (1 to 10) of an extract by its notation. levels.py GRADED.json MATCH.csv BOOK OUT.pkl trains it: on pieces that
have a grade, and on the five versions of each exercise of a book, whose order of difficulty is known."""
import glob, json, os, pickle, sys
import numpy as np
import features

UP = ['notes/beat', 'onsets/beat', 'keysigs', 'accidentals/beat', 'move/beat', 'maxchord', 'maxspan', 'range', 'pitches', 'ledger/beat', 'rhythms', 'triplets', 'offbeat/beat', 'independence', 'lefthand', 'grace']


class Levels:
    """More of any of these can only be harder."""
    columns, shortest = [features.NAMES.index(n) for n in UP], features.NAMES.index('shortest')

    def shape(self, rows):
        rows = np.array(rows); return np.column_stack([rows[:, self.columns], -rows[:, self.shortest]])

    def fit(self, rows, grades, weights):
        from sklearn.ensemble import HistGradientBoostingRegressor
        self.model = HistGradientBoostingRegressor(max_iter=150, learning_rate=.05, max_leaf_nodes=6, min_samples_leaf=8, monotonic_cst=[1] * (len(UP) + 1), l2_regularization=1)
        self.model.fit(self.shape(rows), grades, sample_weight=weights); return self

    def level(self, rows): return self.model.predict(self.shape(rows))


if __name__ == '__main__':
    import pandas as pd
    import levels
    graded, match, book, target = sys.argv[1:5]
    names = pd.read_csv(match).drop_duplicates('mxl').set_index('mxl')
    pieces = [x for x in json.load(open(graded)) if x[1] == 'g' and x[2] and x[3] >= 2]
    rows = np.array([np.mean(x[2], 0) for x in pieces]); grades = np.array([float(names.loc[x[0]].grade) for x in pieces])
    same = pd.Series([str(names.loc[x[0]].pscomp) + str(names.loc[x[0]].pstitle) for x in pieces]); weights = 1 / same.groupby(same).transform('size').values
    exercises, which = [], []
    for path in glob.glob(book + '/*.musicxml'):
        grade, number = os.path.basename(path)[:-9].split('-')[:2]; f = features.feats(features.bars(features.load(path)))
        if f: exercises.append(f); which.append((int(number), int(grade)))
    which = np.array(which); base = levels.Levels().fit(rows, grades, weights)
    mean = pd.Series(base.level(exercises)).groupby(which[:, 0]).transform('mean').values
    model = levels.Levels().fit(np.vstack([rows, exercises]), np.r_[grades, mean + (which[:, 1] - 6) * .5], np.r_[weights, np.full(len(exercises), .25)])
    pickle.dump(model, open(target, 'wb'))
    print('book, mean level of each grade:', pd.Series(model.level(exercises)).groupby(which[:, 1]).mean().round(1).to_dict())
