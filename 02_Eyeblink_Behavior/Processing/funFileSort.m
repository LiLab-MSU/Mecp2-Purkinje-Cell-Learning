function sorted = funFileSort(nameCell)
    [~, idx] = sort( str2double(regexp(nameCell, '\d+', 'match', 'once')) );
    sorted = nameCell(idx);
end
