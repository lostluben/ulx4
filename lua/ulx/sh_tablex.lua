local _scrap_0 = [=[Class: TableX
A static class used for table-specific utility functions that are not specific to Garry's Mod.
]=]
do
  local _class_0
  local InPlaceHelper, InPlaceHelperI
  local _base_0 = { }
  _base_0.__index = _base_0
  _class_0 = setmetatable({
    __init = function() end,
    __base = _base_0,
    __name = "TableX"
  }, {
    __index = _base_0,
    __call = function(cls, ...)
      local _self_0 = setmetatable({}, _base_0)
      cls.__init(_self_0, ...)
      return _self_0
    end
  })
  _base_0.__class = _class_0
  local self = _class_0
  local _scrap_1 = [=[	Function: Count
	Counts the number of elements in a table using pairs.

	Parameters:
		t - The *table* to count.

	Returns:
		The *number* of elements in the table.

	Example:
		:Count( { "apple", "pear", done=true, banana="yellow" } )

		returns...

		:4

	Notes:
		* This is slow and should be avoided if at all possible.
		* Use the '#' operator instead of this if the table only contains numeric indices or if you only care about the numeric indices.
		* Use <IsEmpty> instead of this if you only want to see if a hash table has any values.
		* Complexity is O(n), where n is the number of values in t.
	]=]
  self.Count = function(t)
    local c = 0
    for v in pairs(t) do
      c = c + 1
    end
    return c
  end
  _scrap_1 = [=[	Function: IsEmpty
	Checks if a table contains any values on any type of key.

	Parameters:
		t - The *table* to check.

	Returns:
		A *boolean*, true if the table t has one or more values, false otherwise.

	Notes:
		* This is much faster than <Count> for checking if a table has any elements.
		* Complexity is O(1).
	]=]
  self.IsEmpty = function(t)
    return next(t) == nil
  end
  _scrap_1 = [=[	Function: Empty
	Removes all data from a table.

	Parameters:
		t - The *table* to empty.

	Returns:
		The *table* t.

	Notes:
		* Complexity is O(Count(t)).
	]=]
  self.Empty = function(t)
    for k, v in pairs(t) do
      t[k] = nil
    end
    return t
  end
  _scrap_1 = [=[	Function: Copy
	Make a shallow copy of a table. A shallow copy means that any subtables will still refer to the	same underlying table.

	Parameters:
		t - The *table* to make a copy of.

	Returns:
		The copied *table*.

	Notes:
		* Complexity is O(Count(t)).
	]=]
  self.Copy = function(t)
    local _tbl_0 = { }
    for k, v in pairs(t) do
      _tbl_0[k] = v
    end
    return _tbl_0
  end
  _scrap_1 = [=[	Function: CopyI
	Exactly the same as <Copy> except that it uses fori instead of pairs.
	In general, this means that it only copies numeric keys. See <A Discussion On fori>.
	]=]
  self.CopyI = function(t)
    local _accum_0 = { }
    local _len_0 = 1
    for _index_0 = 1, #t do
      local v = t[_index_0]
      _accum_0[_len_0] = v
      _len_0 = _len_0 + 1
    end
    return _accum_0
  end
  _scrap_1 = [=[	Function: DeepCopy
	Make a deep copy of a table. A deep copy means that any subtables will refer to a new copy of the original subtable.

	Parameters:
		t - The *table* to make a copy of. Must not have any cycles.

	Returns:
		The copied *table*.
	]=]
  self.DeepCopy = function(t)
    local _tbl_0 = { }
    for k, v in pairs(t) do
      _tbl_0[k] = (type(v) == "table" and self.DeepCopy(v) or v)
    end
    return _tbl_0
  end
  InPlaceHelper = function(t, inPlace)
    if inPlace then
      return t
    end
    return self.Copy(t)
  end
  InPlaceHelperI = function(t, inPlace)
    if inPlace then
      return t
    end
    return self.CopyI(t)
  end
  _scrap_1 = [=[	Function: RemoveDuplicateValues
	Removes any duplicate values from a list.

	Parameters:
		list    - The *list* to remove duplicates from.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on list itself, rather than a copy.

	Returns:
		The *list* that was passed in with duplicates removed. Returns the original table reference if in_place is true, a new table otherwise.

	Example:
		:RemoveDuplicateValues( { "apple", "pear", "kiwi", "apple", "banana", "pear", "pear" } )

		returns...
		:{ "apple", "pear", "kiwi", "banana" }

	Notes:
		* This function operates over numeric indices. See <A Discussion On fori>.
		* Complexity is around O(#list * log( #list )).
		* Duplicates are removed after the first value occurs. See example above.
	]=]
  self.RemoveDuplicateValues = function(list, inPlace)
    list = InPlaceHelperI(list, inPlace)
    local i = 2
    while i <= #list do
      local v = list[i]
      for j = 1, i - 1 do
        if list[j] == v then
          table.remove(list, i)
          i = i - 1
          break
        end
      end
      i = i + 1
    end
    return list
  end
  _scrap_1 = [=[	Function: UnionByKey
	Merges two tables by key.

	Parameters:
		tableA  - The first *table* in the union.
		tableB  - The second *table* in the union.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on tableA itself, rather than a copy.

	Returns:
		The union *table*. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:UnionByKey( { apple="red", pear="green", kiwi="hairy" },
		:            { apple="green", pear="green", banana="yellow" } )

		returns...

		:{ apple="green", pear="green", kiwi="hairy", banana="yellow" }

	Notes:
		* If both tables have values on the same key, tableB takes precedence.
		* Complexity is O(Count(tableB)).
	]=]
  self.UnionByKey = function(tableA, tableB, inPlace)
    tableA = InPlaceHelper(tableA, inPlace)
    for k, v in pairs(tableB) do
      tableA[k] = v
    end
    return tableA
  end
  _scrap_1 = [=[	Function: UnionByKeyI
	Exactly the same as <UnionByKey> except that it uses fori instead of pairs. In general, this
	means that it only merges on numeric keys. See <A Discussion On fori>.
	]=]
  self.UnionByKeyI = function(tableA, tableB, inPlace)
    tableA = InPlaceHelperI(tableA, inPlace)
    for i = 1, #tableB do
      if tableB[i] ~= nil then
        tableA[i] = tableB[i]
      end
    end
    return tableA
  end
  _scrap_1 = [=[	Function: Union
	Gets the union of two lists by value. If a value occurs once in listA and once in listB, the result of the union will only have one instance of that value as well.

	Parameters:
		listA - The first *list* in the union.
		listB - The second *list* in the union.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on tableA itself, rather than a copy.

	Returns:
		The union *list*. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:Union( { "apple", "pear", "kiwi" }, { "pear", "apple", "banana" } )

		returns...

		:{ "apple", "pear", "kiwi", "banana" }

	Notes:
		* This function operates over numeric indices. See <A Discussion On fori>.
		* The elements that in the returned table are in the same order they were in tableA and then tableB. See example above.
		* This function properly handles duplicate values in either list. All values will be unique in the resulting list.
		* Complexity is O( (#listA + #listB) * log( (#listA + #listB) ) )
		* You might want to consider using <SetFromList> combined with <UnionByKey> for large tables or if you plan on doing this often.
	]=]
  self.Union = function(listA, listB, inPlace)
    listA = self.Append(listA, listB, inPlace)
    return self.RemoveDuplicateValues(listA, true)
  end
  _scrap_1 = [=[	Function: IntersectionByKey

	Gets the intersection of two tables by key.

	Parameters:
		tableA - The first *table* in the intersection.
		tableB - The second *table* in the intersection.

	Returns:
		The intersection *table*.

	Example:
		:IntersectionByKey( { apple="red", pear="green", kiwi="hairy" },
		:                   { apple="green", pear="green", banana="yellow" } )

		returns...

		:{ apple="green", pear="green" }

	Notes:
		* If both tables have values on the same key, tableB takes precedence.
		* Complexity is O(Count(tableA)).
	]=]
  self.IntersectionByKey = function(tableA, tableB)
    local result = { }
    for k, v in pairs(tableA) do
      result[k] = tableB[k]
    end
    return result
  end
  _scrap_1 = [=[	Function: IntersectionByKeyI
	Exactly the same as <IntersectionByKey> except that it uses fori instead of pairs. In
	general, this means that it only merges on numeric keys. See <A Discussion On fori>.
	]=]
  self.IntersectionByKeyI = function(tableA, tableB)
    local result = { }
    for i = 1, #tableA do
      if tableA[i] ~= nil then
        result[i] = tableB[i]
      end
    end
    return result
  end
  _scrap_1 = [=[	Function: Intersection
	Gets the intersection of two lists by value.

	Parameters:
		listA - The first *list* in the intersection.
		listB - The second *list* in the intersection.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on listA itself, rather than a copy.

	Returns:
		The intersection *list*. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:Intersection( { "apple", "pear", "kiwi" }, { "pear", "apple", "banana" } )

	returns...
		:{ "apple", "pear" }

	Notes:
		* This function operates over numeric indices. See <A Discussion On fori>.
		* The elements that are left in the returned table are in the same order they were in listA. See example above.
		* This function properly handles duplicate values in either list. All values will be unique in the resulting list.
		* Complexity is O(#ListA * #ListB).
		* You might want to consider using <SetFromList> combined with <IntersectionByKey> for large tables or if you plan on doing this often.
	]=]
  self.Intersection = function(listA, listB, inPlace)
    listA = self.RemoveDuplicateValues(listA, inPlace)
    local i = 1
    while i <= #listA do
      if self.HasValueI(listB, listA[i]) then
        i = i + 1
      else
        table.remove(listA, i)
      end
    end
    return listA
  end
  _scrap_1 = [=[	Function: DifferenceByKey
	Gets the difference of two tables by key. Difference is defined as all the keys in table A that are not in table B.

	Parameters:
		tableA - The first *table* in the difference.
		tableB - The second *table* in the difference.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on tableA itself, rather than a copy.

	Returns:
		The difference *table*. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:DifferenceByKey( { apple="red", pear="green", kiwi="hairy" },
		:                 { apple="green", pear="green", banana="yellow" } )

		returns...

		:{ kiwi="hairy" }

	Notes:
		* Complexity is O(Count(tableB)).
	]=]
  self.DifferenceByKey = function(tableA, tableB, inPlace)
    tableA = InPlaceHelper(tableA, inPlace)
    for k, v in pairs(tableB) do
      tableA[k] = nil
    end
    return tableA
  end
  _scrap_1 = [=[	Function: DifferenceByKeyI
	Exactly the same as <DifferenceByKey> except that it uses fori instead of pairs. In general,
	this means that it only performs the difference on numeric keys. See <A Discussion On fori>.
	]=]
  self.DifferenceByKeyI = function(tableA, tableB, inPlace)
    tableA = InPlaceHelperI(tableA, inPlace)
    for i = 1, #tableB do
      if tableB[i] ~= nil then
        tableA[i] = nil
      end
    end
    return tableA
  end
  _scrap_1 = [=[	Function: Difference
	Gets the difference of two lists by value.

	Parameters:
		listA - The first *list* in the difference.
		listB - The second *list* in the difference.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on tableA itself, rather than a copy.

	Returns:
		The difference *list*. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:Difference( { "apple", "pear", "kiwi" }, { "pear", "apple", "banana" } )

		returns...

		:{ "kiwi" }

	Notes:
		* This function operates over numeric indices. See <A Discussion On fori>.
		* The elements that are left in the returned table are in the same order they were in tableA. See example above.
		* This function properly handles duplicate values in either list. All values will be unique in the resulting list.
		* Complexity is O(#listA * #listB).
		* You might want to consider using <SetFromList> combined with <DifferenceByKey> for large tables or if you plan on doing this often.
	]=]
  self.Difference = function(listA, listB, inPlace)
    listA = self.RemoveDuplicateValues(listA, inPlace)
    for _index_0 = 1, #listB do
      local v = listB[_index_0]
      local hasValue, indexValue = self.HasValueI(listA, v)
      if hasValue then
        table.remove(listA, indexValue)
      end
    end
    return listA
  end
  _scrap_1 = [=[	Function: Append
	Appends values with numeric keys from one table to another.

	Parameters:
		listA - The first *list* in the append.
		listB - The second *list* in the append.
		inPlace - An *optional boolean*, defaults to _false_. If true, all operations occur on tableA itself, rather than a copy.

	Returns:
		The *list* result of appending tableB to tableA. Returns tableA if inPlace is true, a new table otherwise.

	Example:
		:Append( { "apple", "banana", "apple", "kiwi" },
		:        { "orange", "pear", "apple" } )

		returns...

		:{ "apple", "banana", "apple", "kiwi", "orange", "pear", "apple" }

	Notes:
		* This function uses fori. See <A Discussion On fori>.
		* Complexity is O(#listB).
	]=]
  self.Append = function(listA, listB, inPlace)
    listA = InPlaceHelperI(listA, inPlace)
    for _index_0 = 1, #listB do
      local v = listB[_index_0]
      table.insert(listA, v)
    end
    return listA
  end
  _scrap_1 = [=[	Function: HasValue
	Checks for the presence of a value in a table.

	Parameters:
		t     - The *table* to check for the value's presence within.
		value - *Any type*, the value to check for within t.

	Returns:
		1 - A *boolean*. True if the table has the value, false otherwise.
		2 - A value of *any type*. The first key the value was found under if it was found, nil otherwise.

	Example:
		:HasValue( { apple="red", pear="green", kiwi="hairy" }, "green" )

		returns...

		:true, "pear"
	]=]
  self.HasValue = function(t, value)
    for k, v in pairs(t) do
      if v == value then
        return true, k
      end
    end
    return false, nil
  end
  _scrap_1 = [=[	Function: HasValueI
	Exactly the same as <HasValue> except that it uses fori instead of pairs.
	In general, this means that it only checks numeric keys. See <A Discussion On fori>.
	]=]
  self.HasValueI = function(t, value)
    for i = 1, #t do
      if t[i] == value then
        return true, i
      end
    end
    return false, nil
  end
  _scrap_1 = [=[	Function: SetFromList
	Creates a set from a list. A list is defined as a table with all numeric keys in sequential order (such as {"red", "yellow", "green"}).
	A set is defined as a table that only uses the boolean value true for keys that exist in the table.
	This function takes the values from the list and makes them the keys in a set, all with the value of 'true'.
	Note that you lose ordering and duplicates in the list during this conversion, but gain ease of testing for a value's existence in the table.
	One simply needs to test whether the value of a key is true or nil.

	Parameters:
		list - The *list*.

	Returns:
		The *table* representing the set.

	Example:
		:SetFromList( { "apple", "banana", "kiwi", "pear" } )

		returns...

		:{ apple=true, banana=true, kiwi=true, pear=true }

	Notes:
		* This function uses fori during the conversion process. See <A Discussion On fori>.
		* Complexity is O(#list).
	]=]
  self.SetFromList = function(list)
    local _tbl_0 = { }
    for _index_0 = 1, #list do
      local v = list[_index_0]
      _tbl_0[v] = true
    end
    return _tbl_0
  end
  ulx.TableX = _class_0
  return _class_0
end
